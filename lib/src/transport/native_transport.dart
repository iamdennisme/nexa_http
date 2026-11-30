import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../api/nexa_http_exception.dart';
import '../api/nexa_http_response.dart';
import '../api/response_body.dart';
import 'native_bindings.dart';
import 'native_error_decoder.dart';
import 'response_body_owner.dart';

typedef NativeRequestBodyCopier =
    void Function(Uint8List source, Pointer<Uint8> destination);

final class NativeTransport {
  NativeTransport({
    Duration? timeout,
    String? userAgent,
    NexaHttpBindings? bindings,
    NativeRequestBodyCopier copyRequestBody = _copyBody,
  }) : _timeout = timeout,
       _userAgent = userAgent,
       _bindings = bindings ?? const FfiNexaHttpBindings(),
       _copyRequestBody = copyRequestBody;

  final Duration? _timeout;
  final String? _userAgent;
  final NexaHttpBindings _bindings;
  final NativeRequestBodyCopier _copyRequestBody;

  int? _clientId;
  bool _isClosed = false;
  NativeCallable<NexaHttpExecuteCallbackFunction>? _executeCallback;
  NativeFinalizer? _binaryResultFinalizer;
  _PendingRequestRegistry? _pendingRequests;

  Future<NexaHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, List<String>> headers = const <String, List<String>>{},
    Uint8List? bodyBytes,
    Duration? timeout,
    Future<void>? cancelFuture,
  }) async {
    if (_isClosed) {
      throw StateError('This NexaHttpClient has already been closed.');
    }

    final normalizedMethod = method.trim().toUpperCase();
    if (normalizedMethod.isEmpty) {
      throw NexaHttpException(
        kind: NexaHttpFailureKind.invalidRequest,
        message: 'HTTP request method must not be empty.',
        uri: uri,
        diagnostics: const <String, Object?>{'stage': 'request_validation'},
      );
    }
    if (!uri.hasScheme || uri.host.isEmpty) {
      throw NexaHttpException(
        kind: NexaHttpFailureKind.invalidRequest,
        message: 'Request URI must be absolute with a scheme and host.',
        uri: uri,
        diagnostics: const <String, Object?>{'stage': 'request_validation'},
      );
    }

    var isCanceled = false;
    void Function()? cancelNative;
    if (cancelFuture != null) {
      unawaited(
        cancelFuture.then<void>(
          (_) {
            isCanceled = true;
            cancelNative?.call();
          },
          onError: (_, _) {
            isCanceled = true;
            cancelNative?.call();
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);
      if (isCanceled) {
        throw NativeErrorDecoder.canceled(
          stage: 'transport_preflight',
          uri: uri,
        );
      }
    }

    final clientId = _ensureClient();
    if (isCanceled) {
      throw NativeErrorDecoder.canceled(stage: 'transport_preflight', uri: uri);
    }

    final pendingRequests = _pendingRequests!;
    final requestId = pendingRequests.nextRequestId();
    final encodedRequest = _EncodedNativeRequest.encode(
      method: normalizedMethod,
      url: uri.toString(),
      headers: headers,
      bodyBytes: bodyBytes,
      timeoutMs: timeout?.inMilliseconds,
      allocateBody: _bindings.allocRequestBody,
      copyBody: _copyRequestBody,
      releaseBody: _bindings.freeRequestBody,
    );
    final completer = pendingRequests.register(requestId);

    try {
      final dispatched = _bindings.executeAsync(
        clientId,
        requestId,
        encodedRequest.pointer,
        _executeCallback!.nativeFunction,
      );
      if (dispatched == 0) {
        throw NativeErrorDecoder.unavailable(
          message:
              'The nexa_http native library failed to dispatch the request.',
          stage: 'request_dispatch',
          uri: uri,
          diagnostics: const <String, Object?>{
            'native_code': 'ffi_dispatch_failed',
          },
        );
      }
      encodedRequest.transferBodyOwnership();

      void forwardCancel() {
        if (completer.isCompleted) {
          return;
        }
        final accepted = _bindings.cancelRequest(clientId, requestId) == 1;
        if (!accepted) {
          return;
        }
        final canceledCompleter = pendingRequests.remove(requestId);
        if (canceledCompleter != null && !canceledCompleter.isCompleted) {
          canceledCompleter.completeError(
            NativeErrorDecoder.canceled(stage: 'request_cancel', uri: uri),
          );
        }
      }

      cancelNative = forwardCancel;
      if (isCanceled) {
        forwardCancel();
      }
    } catch (error, stackTrace) {
      pendingRequests.remove(requestId);
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      encodedRequest.dispose();
    }

    return completer.future;
  }

  Future<void> close() async {
    if (_isClosed) {
      return;
    }
    _isClosed = true;

    final clientId = _clientId;
    _clientId = null;
    if (clientId != null) {
      _bindings.closeClient(clientId);
    }
    _pendingRequests?.dispose();
  }

  int _ensureClient() {
    if (_isClosed) {
      throw StateError('This NexaHttpClient has already been closed.');
    }
    final existing = _clientId;
    if (existing != null) {
      return existing;
    }

    try {
      _ensureRuntimeHandles();
      final arena = Arena();
      try {
        final configPtr = arena<NexaHttpClientConfigArgs>();
        final userAgent = _userAgent;
        final encodedUserAgent = userAgent == null
            ? null
            : _NativeUtf8Slice.allocate(userAgent, arena);
        final timeoutMs = _timeout?.inMilliseconds;
        configPtr.ref
          ..user_agent_ptr = encodedUserAgent?.pointer.cast() ?? nullptr
          ..user_agent_len = encodedUserAgent?.length ?? 0
          ..timeout_ms = timeoutMs ?? 0
          ..has_timeout = timeoutMs == null ? 0 : 1;

        final clientId = _bindings.createClient(configPtr);
        if (clientId == 0) {
          throw _takeBootstrapError();
        }
        _clientId = clientId;
        return clientId;
      } finally {
        arena.releaseAll();
      }
    } on NexaHttpException {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        NativeErrorDecoder.unavailable(
          message: 'The nexa_http Native Asset bindings are unavailable.',
          stage: 'native_client_create',
          error: error,
        ),
        stackTrace,
      );
    }
  }

  void _ensureRuntimeHandles() {
    if (_executeCallback != null && _pendingRequests != null) {
      return;
    }
    final finalizerAddress = _bindings.binaryResultFreeAddress;
    _binaryResultFinalizer = finalizerAddress == nullptr
        ? null
        : NativeFinalizer(finalizerAddress.cast());
    _executeCallback = NativeCallable<NexaHttpExecuteCallbackFunction>.listener(
      _handleExecuteCallback,
    );
    _pendingRequests = _PendingRequestRegistry(
      onDrainedAfterDispose: () {
        final callback = _executeCallback;
        _executeCallback = null;
        callback?.close();
      },
    );
  }

  NexaHttpException _takeBootstrapError() {
    final errorPointer = _bindings.takeLastErrorJson();
    try {
      return NativeErrorDecoder.decodeJsonPointer(
        errorPointer,
        stage: 'client_create',
        fallbackNativeCode: 'native_bootstrap_failed',
        nullPointerKind: NexaHttpFailureKind.unavailable,
        nullPointerMessage:
            'The nexa_http native library failed to create an HTTP client.',
      );
    } finally {
      if (errorPointer != nullptr) {
        _bindings.freeString(errorPointer);
      }
    }
  }

  void _handleExecuteCallback(
    int requestId,
    Pointer<NexaHttpBinaryResult> resultPointer,
  ) {
    final completer = _pendingRequests?.remove(requestId);
    if (completer == null || completer.isCompleted) {
      _bindings.freeBinaryResult(resultPointer);
      return;
    }

    try {
      completer.complete(_decodeBinaryResult(resultPointer));
    } on Object catch (error, stackTrace) {
      completer.completeError(error, stackTrace);
    }
  }

  NexaHttpResponse _decodeBinaryResult(
    Pointer<NexaHttpBinaryResult> resultPointer,
  ) {
    if (resultPointer == nullptr) {
      throw NativeErrorDecoder.internal(
        message: 'The nexa_http native library returned a null binary result.',
        stage: 'response_decode',
        diagnostics: const <String, Object?>{
          'native_code': 'ffi_invalid_response',
        },
      );
    }

    var releaseResult = true;
    try {
      final result = resultPointer.ref;
      if (result.is_success == 0) {
        throw NativeErrorDecoder.decodeJsonPointer(
          result.error_json,
          stage: 'response_error_decode',
          fallbackNativeCode: 'ffi_invalid_response',
          nullPointerKind: NexaHttpFailureKind.internal,
          nullPointerMessage:
              'The nexa_http native library returned an invalid error result.',
        );
      }

      final statusCode = result.status_code;
      final headers = _decodeHeaders(result.headers_ptr, result.headers_len);
      final finalUrl = _decodeFinalUri(
        result.final_url_ptr,
        result.final_url_len,
      );

      final ResponseBodyOwner bodyOwner;
      if (result.body_len == 0) {
        releaseResult = false;
        _bindings.freeBinaryResult(resultPointer);
        bodyOwner = DartResponseBodyOwner(Uint8List(0));
      } else {
        if (result.body_ptr == nullptr) {
          throw NativeErrorDecoder.internal(
            message:
                'The nexa_http native library returned a null body pointer for a non-empty response body.',
            stage: 'response_body_decode',
            diagnostics: const <String, Object?>{
              'native_code': 'ffi_invalid_response',
            },
          );
        }
        bodyOwner = NativeResponseBodyOwner(
          result.body_ptr.asTypedList(result.body_len),
          release: () => _bindings.freeBinaryResult(resultPointer),
          finalizer: _binaryResultFinalizer,
          finalizerToken: resultPointer.cast(),
          externalSize: result.body_len,
        );
        releaseResult = false;
      }

      return NexaHttpResponse(
        statusCode: statusCode,
        headers: headers,
        finalUrl: finalUrl,
        body: ResponseBodyTransportAccess.adopt(bodyOwner),
      );
    } catch (_) {
      if (releaseResult) {
        _bindings.freeBinaryResult(resultPointer);
      }
      rethrow;
    }
  }

  Map<String, List<String>> _decodeHeaders(
    Pointer<NexaHttpHeaderEntry> headersPointer,
    int headersLength,
  ) {
    if (headersLength == 0) {
      return const <String, List<String>>{};
    }
    if (headersPointer == nullptr) {
      throw NativeErrorDecoder.internal(
        message:
            'The nexa_http native library returned invalid response headers.',
        stage: 'response_headers_decode',
        diagnostics: const <String, Object?>{
          'native_code': 'ffi_invalid_response',
        },
      );
    }

    final headers = <String, List<String>>{};
    for (var index = 0; index < headersLength; index += 1) {
      final entry = (headersPointer + index).ref;
      final name = _decodeSizedString(
        entry.name_ptr,
        entry.name_len,
        fieldName: 'response header name',
      ).toLowerCase();
      final value = _decodeSizedString(
        entry.value_ptr,
        entry.value_len,
        fieldName: 'response header value',
      );
      (headers[name] ??= <String>[]).add(value);
    }
    return headers;
  }

  Uri? _decodeFinalUri(Pointer<Char> finalUrlPointer, int finalUrlLength) {
    if (finalUrlLength == 0) {
      return null;
    }
    final value = _decodeSizedString(
      finalUrlPointer,
      finalUrlLength,
      fieldName: 'final response URL',
    );
    try {
      return Uri.parse(value);
    } on FormatException catch (error) {
      throw NativeErrorDecoder.internal(
        message:
            'The nexa_http native library returned an invalid final response URL.',
        stage: 'response_final_url_decode',
        error: error,
        diagnostics: <String, Object?>{
          'native_code': 'ffi_invalid_response',
          'native_value': value,
        },
      );
    }
  }

  String _decodeSizedString(
    Pointer<Char> pointer,
    int length, {
    required String fieldName,
  }) {
    if (length == 0) {
      return '';
    }
    if (pointer == nullptr) {
      throw NativeErrorDecoder.internal(
        message:
            'The nexa_http native library returned a null pointer for $fieldName.',
        stage: 'response_field_decode',
        diagnostics: <String, Object?>{
          'field': fieldName,
          'native_code': 'ffi_invalid_response',
        },
      );
    }
    return pointer.cast<Utf8>().toDartString(length: length);
  }
}

final class _PendingRequestRegistry {
  _PendingRequestRegistry({required void Function() onDrainedAfterDispose})
    : _onDrainedAfterDispose = onDrainedAfterDispose;

  final void Function() _onDrainedAfterDispose;
  final Map<int, Completer<NexaHttpResponse>> _pending =
      <int, Completer<NexaHttpResponse>>{};

  int _sequence = 0;
  bool _disposeRequested = false;
  bool _isDisposed = false;

  int nextRequestId() {
    _sequence += 1;
    return _sequence;
  }

  Completer<NexaHttpResponse> register(int requestId) {
    final completer = Completer<NexaHttpResponse>();
    _pending[requestId] = completer;
    return completer;
  }

  Completer<NexaHttpResponse>? remove(int requestId) {
    final removed = _pending.remove(requestId);
    _checkDrained();
    return removed;
  }

  void dispose() {
    if (_disposeRequested || _isDisposed) {
      return;
    }
    _disposeRequested = true;
    _checkDrained();
  }

  void _checkDrained() {
    if (!_disposeRequested || _pending.isNotEmpty || _isDisposed) {
      return;
    }
    _isDisposed = true;
    _onDrainedAfterDispose();
  }
}

final class _EncodedNativeRequest {
  _EncodedNativeRequest._({
    required Arena arena,
    required this.pointer,
    required this.releaseBody,
    required this.bodyPointer,
    required this.bodyLength,
    required this.bodyOwned,
  }) : _arena = arena;

  final Arena _arena;
  final Pointer<NexaHttpRequestArgs> pointer;
  final void Function(Pointer<Uint8> bodyPointer, int bodyLength) releaseBody;
  final Pointer<Uint8> bodyPointer;
  final int bodyLength;
  bool bodyOwned;

  factory _EncodedNativeRequest.encode({
    required String method,
    required String url,
    required Map<String, List<String>> headers,
    required Uint8List? bodyBytes,
    required int? timeoutMs,
    required Pointer<Uint8> Function(int bodyLength) allocateBody,
    required NativeRequestBodyCopier copyBody,
    required void Function(Pointer<Uint8> bodyPointer, int bodyLength)
    releaseBody,
  }) {
    final arena = Arena();
    final pointer = arena<NexaHttpRequestArgs>();
    final encodedMethod = _NativeUtf8Slice.allocate(method, arena);
    final encodedUrl = _NativeUtf8Slice.allocate(url, arena);

    final flattenedHeaders = <MapEntry<String, String>>[];
    for (final entry in headers.entries) {
      for (final value in entry.value) {
        flattenedHeaders.add(MapEntry<String, String>(entry.key, value));
      }
    }
    final headersPointer = flattenedHeaders.isEmpty
        ? nullptr
        : arena<NexaHttpHeaderEntry>(flattenedHeaders.length);
    for (var index = 0; index < flattenedHeaders.length; index += 1) {
      final header = flattenedHeaders[index];
      final name = _NativeUtf8Slice.allocate(header.key, arena);
      final value = _NativeUtf8Slice.allocate(header.value, arena);
      headersPointer[index]
        ..name_ptr = name.pointer.cast()
        ..name_len = name.length
        ..value_ptr = value.pointer.cast()
        ..value_len = value.length;
    }

    final hasBody = bodyBytes != null && bodyBytes.isNotEmpty;
    final bodyPointer = hasBody ? allocateBody(bodyBytes.length) : nullptr;
    if (hasBody && bodyPointer == nullptr) {
      arena.releaseAll();
      throw NativeErrorDecoder.internal(
        message:
            'The nexa_http native library failed to allocate request body memory.',
        stage: 'request_body_allocation',
        diagnostics: <String, Object?>{'body_length': bodyBytes.length},
      );
    }
    if (hasBody) {
      try {
        copyBody(bodyBytes, bodyPointer);
      } catch (error, stackTrace) {
        releaseBody(bodyPointer, bodyBytes.length);
        arena.releaseAll();
        Error.throwWithStackTrace(error, stackTrace);
      }
    }

    final bodyLength = hasBody ? bodyBytes.length : 0;
    pointer.ref
      ..method_ptr = encodedMethod.pointer.cast()
      ..method_len = encodedMethod.length
      ..url_ptr = encodedUrl.pointer.cast()
      ..url_len = encodedUrl.length
      ..headers_ptr = headersPointer
      ..headers_len = flattenedHeaders.length
      ..body_ptr = bodyPointer
      ..body_len = bodyLength
      ..body_owned = hasBody ? 1 : 0
      ..timeout_ms = timeoutMs ?? 0
      ..has_timeout = timeoutMs == null ? 0 : 1;

    return _EncodedNativeRequest._(
      arena: arena,
      pointer: pointer,
      releaseBody: releaseBody,
      bodyPointer: bodyPointer,
      bodyLength: bodyLength,
      bodyOwned: hasBody,
    );
  }

  void transferBodyOwnership() {
    bodyOwned = false;
  }

  void dispose() {
    if (bodyOwned && bodyPointer != nullptr && bodyLength > 0) {
      releaseBody(bodyPointer, bodyLength);
    }
    _arena.releaseAll();
  }
}

void _copyBody(Uint8List source, Pointer<Uint8> destination) {
  destination.asTypedList(source.length).setAll(0, source);
}

final class _NativeUtf8Slice {
  const _NativeUtf8Slice(this.pointer, this.length);

  final Pointer<Utf8> pointer;
  final int length;

  factory _NativeUtf8Slice.allocate(String value, Arena arena) {
    final encoded = utf8.encode(value);
    final pointer = arena<Uint8>(encoded.length + 1);
    final bytes = pointer.asTypedList(encoded.length + 1);
    bytes.setAll(0, encoded);
    bytes[encoded.length] = 0;
    return _NativeUtf8Slice(pointer.cast(), encoded.length);
  }
}
