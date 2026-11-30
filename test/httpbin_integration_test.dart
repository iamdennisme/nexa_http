import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:nexa_http/nexa_http.dart';
import 'package:test/test.dart';

final Uri _baseUri = Uri.parse(
  Platform.environment['NEXA_HTTP_TEST_BASE_URL'] ?? 'https://httpbin.org',
);

/// Test-harness retry solely for transient public httpbin.org 502/503/504 responses.
Future<NexaHttpResponse> _sendHttpbin(
  NexaHttpClient client, {
  required String method,
  required String path,
  Map<String, String>? queryParameters,
  Map<String, List<String>> headers = const <String, List<String>>{},
  Uint8List? bodyBytes,
  Duration? timeout,
}) async {
  final uri = _baseUri.replace(path: path, queryParameters: queryParameters);
  for (var attempt = 0; attempt < 3; attempt += 1) {
    final response = await client.send(
      method: method,
      uri: uri,
      headers: headers,
      bodyBytes: bodyBytes,
      timeout: timeout,
    );
    final isTransientGateway =
        response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504;
    if (!isTransientGateway || attempt == 2) {
      return response;
    }
    response.body.close();
    await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
  }
  throw StateError('Unreachable');
}

void main() {
  group('Native Assets live httpbin.org integration', () {
    late NexaHttpClient client;

    setUp(() {
      client = NexaHttpClient(
        timeout: const Duration(seconds: 20),
        userAgent: 'nexa-http-dart-test/3.0',
      );
    });

    tearDown(() async {
      await client.close();
    });

    test('GET query parameters and custom headers', () async {
      final response = await _sendHttpbin(
        client,
        method: 'GET',
        path: '/get',
        queryParameters: const <String, String>{'source': 'dart-test'},
        headers: const <String, List<String>>{
          'x-nexa-trace': <String>['dart-native-asset'],
        },
      );
      expect(response.statusCode, 200);
      final decoded =
          jsonDecode(await response.body.string()) as Map<String, dynamic>;
      expect((decoded['args'] as Map<String, dynamic>)['source'], 'dart-test');
      final echoedHeaders = decoded['headers'] as Map<String, dynamic>;
      expect(echoedHeaders['X-Nexa-Trace'], 'dart-native-asset');
      expect(echoedHeaders['User-Agent'], 'nexa-http-dart-test/3.0');
    });

    test('POST, PUT, PATCH, DELETE, and HEAD', () async {
      for (final (method, path) in const <(String, String)>[
        ('POST', '/post'),
        ('PUT', '/put'),
        ('PATCH', '/patch'),
        ('DELETE', '/delete'),
      ]) {
        final payload = jsonEncode(<String, String>{'verb': method});
        final response = await _sendHttpbin(
          client,
          method: method,
          path: path,
          headers: const <String, List<String>>{
            'content-type': <String>['application/json'],
          },
          bodyBytes: Uint8List.fromList(utf8.encode(payload)),
        );
        expect(response.statusCode, 200, reason: '$method should return 200');
        final body = await response.body.string();
        expect(body, contains(method));
      }

      final head = await _sendHttpbin(client, method: 'HEAD', path: '/get');
      expect(head.statusCode, 200);
      expect(await head.body.bytes(), isEmpty);
    });

    test('non-2xx status codes return as normal responses', () async {
      for (final code in const <int>[204, 404, 500]) {
        final response = await _sendHttpbin(
          client,
          method: 'GET',
          path: '/status/$code',
        );
        expect(response.statusCode, code);
        response.body.close();
      }
    });

    test('redirects update finalUrl', () async {
      final response = await _sendHttpbin(
        client,
        method: 'GET',
        path: '/redirect/1',
      );
      expect(response.statusCode, 200);
      expect(response.finalUrl?.path, '/get');
      response.body.close();
    });

    test('binary bytes and PNG image responses', () async {
      final bytesResp = await _sendHttpbin(
        client,
        method: 'GET',
        path: '/bytes/2048',
      );
      expect(bytesResp.statusCode, 200);
      final bytes = await bytesResp.body.bytes();
      expect(bytes.length, 2048);

      final imageResp = await _sendHttpbin(
        client,
        method: 'GET',
        path: '/image/png',
      );
      expect(imageResp.statusCode, 200);
      final png = await imageResp.body.bytes();
      expect(png.sublist(0, 8), <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    });

    test('timeout and inflight cancelFuture map to timeout and canceled', () async {
      await expectLater(
        () => client.send(
          method: 'GET',
          uri: _baseUri.replace(path: '/delay/3'),
          timeout: const Duration(milliseconds: 400),
        ),
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.timeout,
          ),
        ),
      );

      final cancel = Completer<void>();
      final inflight = client.send(
        method: 'GET',
        uri: _baseUri.replace(path: '/delay/5'),
        cancelFuture: cancel.future,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      cancel.complete();
      await expectLater(
        inflight,
        throwsA(
          isA<NexaHttpException>().having(
            (e) => e.kind,
            'kind',
            NexaHttpFailureKind.canceled,
          ),
        ),
      );
    });
  });
}
