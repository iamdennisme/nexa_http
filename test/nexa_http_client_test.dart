import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:nexa_http/nexa_http.dart';
import 'package:nexa_http/src/api/response_body.dart'
    show ResponseBodyTransportAccess;
import 'package:nexa_http/src/transport/native_bindings.dart';
import 'package:nexa_http/src/transport/native_error_decoder.dart';
import 'package:nexa_http/src/transport/response_body_owner.dart';
import 'package:test/test.dart';

final class _FakeBindings implements NexaHttpBindings {
  int createClientResult = 1;
  int executeAsyncResult = 1;
  int cancelResult = 1;
  int closedClientCount = 0;
  int allocatedBodyBytes = 0;
  int freedBodyCount = 0;
  int freedBinaryResults = 0;
  String? bootstrapErrorJson;

  final List<
    (int clientId, int requestId, String method, String url, Uint8List body)
  >
  dispatched = [];
  final Map<int, NexaHttpExecuteCallback> callbacks = {};

  @override
  int createClient(Pointer<NexaHttpClientConfigArgs> configArgs) {
    return createClientResult;
  }

  @override
  Pointer<Char> takeLastErrorJson() {
    final json = bootstrapErrorJson;
    if (json == null) {
      return nullptr;
    }
    return json.toNativeUtf8().cast<Char>();
  }

  @override
  void freeString(Pointer<Char> value) {
    if (value != nullptr) {
      malloc.free(value);
    }
  }

  @override
  Pointer<Uint8> allocRequestBody(int bodyLength) {
    allocatedBodyBytes += bodyLength;
    return malloc<Uint8>(bodyLength);
  }

  @override
  void freeRequestBody(Pointer<Uint8> body, int bodyLength) {
    freedBodyCount += 1;
    if (body != nullptr) {
      malloc.free(body);
    }
  }

  @override
  int executeAsync(
    int clientId,
    int requestId,
    Pointer<NexaHttpRequestArgs> requestArgs,
    NexaHttpExecuteCallback callback,
  ) {
    final ref = requestArgs.ref;
    final method = ref.method_ptr.cast<Utf8>().toDartString(
      length: ref.method_len,
    );
    final url = ref.url_ptr.cast<Utf8>().toDartString(length: ref.url_len);
    final body = ref.body_len == 0
        ? Uint8List(0)
        : Uint8List.fromList(ref.body_ptr.asTypedList(ref.body_len));
    dispatched.add((clientId, requestId, method, url, body));
    callbacks[requestId] = callback;
    if (executeAsyncResult == 1 && ref.body_owned == 1 && ref.body_ptr != nullptr) {
      // Simulate Rust adopting and freeing the owned request body.
      malloc.free(ref.body_ptr);
    }
    return executeAsyncResult;
  }

  @override
  int cancelRequest(int clientId, int requestId) => cancelResult;

  @override
  void closeClient(int clientId) {
    closedClientCount += 1;
  }

  @override
  void freeBinaryResult(Pointer<NexaHttpBinaryResult> result) {
    freedBinaryResults += 1;
    if (result != nullptr) {
      final ref = result.ref;
      if (ref.body_ptr != nullptr) {
        malloc.free(ref.body_ptr);
      }
      if (ref.error_json != nullptr) {
        malloc.free(ref.error_json);
      }
      malloc.free(result);
    }
  }

  @override
  Pointer<NativeFunction<Void Function(Pointer<NexaHttpBinaryResult>)>>
  get binaryResultFreeAddress => nullptr;
}

void main() {
  group('NexaHttpClient + NativeTransport seam', () {
    test('rejects empty method and relative URI as invalidRequest', () async {
      final bindings = _FakeBindings();
      final client = NexaHttpClient.withBindings(bindings: bindings);
      addTearDown(client.close);

      await expectLater(
        () => client.send(method: '  ', uri: Uri.parse('https://httpbin.org/get')),
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.invalidRequest,
          ),
        ),
      );

      await expectLater(
        () => client.send(method: 'GET', uri: Uri.parse('/relative/path')),
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.invalidRequest,
          ),
        ),
      );
      expect(bindings.dispatched, isEmpty);
    });

    test('pre-canceled cancelFuture fails before native dispatch', () async {
      final bindings = _FakeBindings();
      final client = NexaHttpClient.withBindings(bindings: bindings);
      addTearDown(client.close);

      await expectLater(
        () => client.send(
          method: 'GET',
          uri: Uri.parse('https://httpbin.org/delay/3'),
          cancelFuture: Future<void>.value(),
        ),
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.canceled,
          ),
        ),
      );
      expect(bindings.dispatched, isEmpty);
    });

    test('inflight cancelFuture cancels pending request and closes cleanly', () async {
      final bindings = _FakeBindings();
      final client = NexaHttpClient.withBindings(bindings: bindings);
      final cancelCompleter = Completer<void>();

      final future = client.send(
        method: 'POST',
        uri: Uri.parse('https://httpbin.org/post'),
        bodyBytes: Uint8List.fromList(utf8.encode('payload')),
        cancelFuture: cancelCompleter.future,
      );

      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(bindings.dispatched, hasLength(1));
      expect(bindings.allocatedBodyBytes, 7);

      cancelCompleter.complete();
      await expectLater(
        future,
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.canceled,
          ),
        ),
      );

      await client.close();
      expect(bindings.closedClientCount, 1);
    });

    test('dispatch failure frees request body and drains pending registry', () async {
      final bindings = _FakeBindings()..executeAsyncResult = 0;
      final client = NexaHttpClient.withBindings(bindings: bindings);

      await expectLater(
        () => client.send(
          method: 'POST',
          uri: Uri.parse('https://httpbin.org/post'),
          bodyBytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
        ),
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.unavailable,
          ),
        ),
      );

      expect(bindings.freedBodyCount, 1);
      await client.close();
      expect(bindings.closedClientCount, 1);
    });

    test('bootstrap error maps to typed NexaHttpFailureKind', () async {
      final bindings = _FakeBindings()
        ..createClientResult = 0
        ..bootstrapErrorJson = jsonEncode(<String, Object?>{
          'code': 'native_bootstrap_failed',
          'message': 'Bootstrap failed.',
          'is_timeout': false,
          'details': <String, Object?>{'native_code': 'invalid_proxy'},
        });
      final client = NexaHttpClient.withBindings(bindings: bindings);
      addTearDown(client.close);

      await expectLater(
        () => client.send(method: 'GET', uri: Uri.parse('https://httpbin.org/get')),
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.configuration,
          ),
        ),
      );
    });

    test('send after close throws StateError', () async {
      final bindings = _FakeBindings();
      final client = NexaHttpClient.withBindings(bindings: bindings);
      await client.close();

      await expectLater(
        () => client.send(method: 'GET', uri: Uri.parse('https://httpbin.org/get')),
        throwsStateError,
      );
    });
  });

  group('ResponseBody single-consumption ownership', () {
    test('native body releases exactly once on bytes(), string(), or close()', () async {
      var releases = 0;
      final body1 = ResponseBodyTransportAccess.adopt(
        NativeResponseBodyOwner(
          Uint8List.fromList(utf8.encode('hello')),
          release: () => releases += 1,
        ),
      );
      expect(await body1.string(), 'hello');
      expect(releases, 1);
      await expectLater(body1.bytes, throwsStateError);
      body1.close();
      expect(releases, 1);

      var bytesReleases = 0;
      final body2 = ResponseBodyTransportAccess.adopt(
        NativeResponseBodyOwner(
          Uint8List.fromList(<int>[1, 2, 3]),
          release: () => bytesReleases += 1,
        ),
      );
      expect(await body2.bytes(), Uint8List.fromList(<int>[1, 2, 3]));
      expect(bytesReleases, 1);

      var closeReleases = 0;
      final body3 = ResponseBodyTransportAccess.adopt(
        NativeResponseBodyOwner(
          Uint8List.fromList(<int>[9, 8]),
          release: () => closeReleases += 1,
        ),
      );
      body3.close();
      body3.close();
      expect(closeReleases, 1);
      await expectLater(body3.string, throwsStateError);
    });
  });

  group('NativeErrorDecoder taxonomy', () {
    test('maps all native error categories to the 7 public kinds', () {
      expect(
        NativeErrorDecoder.decodeMap(<String, Object?>{
          'code': 'timeout',
          'message': 'timed out',
          'is_timeout': true,
        }).kind,
        NexaHttpFailureKind.timeout,
      );
      expect(
        NativeErrorDecoder.decodeMap(<String, Object?>{
          'code': 'network',
          'message': 'refused',
        }).kind,
        NexaHttpFailureKind.network,
      );
      expect(
        NativeErrorDecoder.decodeMap(<String, Object?>{
          'code': 'invalid_request',
          'message': 'bad header',
        }).kind,
        NexaHttpFailureKind.invalidRequest,
      );
      expect(
        NativeErrorDecoder.decodeMap(<String, Object?>{
          'code': 'invalid_config',
          'message': 'bad config',
        }).kind,
        NexaHttpFailureKind.configuration,
      );
      expect(
        NativeErrorDecoder.decodeMap(<String, Object?>{
          'code': 'canceled',
          'message': 'canceled',
        }).kind,
        NexaHttpFailureKind.canceled,
      );
      expect(
        NativeErrorDecoder.decodeMap(<String, Object?>{
          'code': 'unknown_future_rust_code',
          'message': 'mystery',
        }).kind,
        NexaHttpFailureKind.internal,
      );
    });
  });
}
