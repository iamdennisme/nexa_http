import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:nexa_http/nexa_http.dart' as nexa;

final class NexaDioHttpClientAdapter implements HttpClientAdapter {
  NexaDioHttpClientAdapter({
    nexa.NexaHttpClient? client,
    Duration? timeout,
    String? userAgent,
  }) : _client =
           client ?? nexa.NexaHttpClient(timeout: timeout, userAgent: userAgent),
       _ownsClient = client == null;

  final nexa.NexaHttpClient _client;
  final bool _ownsClient;
  bool _isClosed = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (_isClosed) {
      throw StateError('This NexaDioHttpClientAdapter has already been closed.');
    }

    final bodyBytes = await _collectRequestStream(requestStream);
    final headers = _normalizeHeaders(options);
    final timeout = _resolveTimeout(options);

    try {
      final response = await _client.send(
        method: options.method,
        uri: options.uri,
        headers: headers,
        bodyBytes: bodyBytes,
        timeout: timeout,
        cancelFuture: cancelFuture,
      );
      final bytes = await response.body.bytes();
      final finalUrl = response.finalUrl;
      final dioBody = ResponseBody.fromBytes(
        bytes,
        response.statusCode,
        headers: response.headers,
        isRedirect: finalUrl != null,
      );
      if (finalUrl != null) {
        dioBody.redirects = <RedirectRecord>[
          RedirectRecord(response.statusCode, options.method, finalUrl),
        ];
      }
      return dioBody;
    } on nexa.NexaHttpException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        _mapException(options, error, stackTrace),
        stackTrace,
      );
    }
  }

  @override
  void close({bool force = false}) {
    if (_isClosed) {
      return;
    }
    _isClosed = true;
    if (_ownsClient) {
      unawaited(_client.close());
    }
  }

  static Future<Uint8List?> _collectRequestStream(
    Stream<Uint8List>? requestStream,
  ) async {
    if (requestStream == null) {
      return null;
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in requestStream) {
      if (chunk.isNotEmpty) {
        builder.add(chunk);
      }
    }
    final bytes = builder.takeBytes();
    return bytes.isEmpty ? null : bytes;
  }

  static Map<String, List<String>> _normalizeHeaders(RequestOptions options) {
    final normalized = <String, List<String>>{};
    var hasContentType = false;
    options.headers.forEach((rawKey, rawValue) {
      if (rawValue == null) {
        return;
      }
      final key = rawKey.trim().toLowerCase();
      if (key.isEmpty) {
        return;
      }
      if (key == Headers.contentTypeHeader) {
        hasContentType = true;
      }
      final bucket = normalized[key] ??= <String>[];
      if (rawValue is Iterable) {
        for (final item in rawValue) {
          if (item != null) {
            bucket.add(item.toString());
          }
        }
      } else {
        bucket.add(rawValue.toString());
      }
    });

    final contentType = options.contentType;
    if (!hasContentType && contentType != null && contentType.isNotEmpty) {
      normalized[Headers.contentTypeHeader] = <String>[contentType];
    }
    return normalized;
  }

  static Duration? _resolveTimeout(RequestOptions options) {
    return options.receiveTimeout ??
        options.connectTimeout ??
        options.sendTimeout;
  }

  static DioException _mapException(
    RequestOptions options,
    nexa.NexaHttpException error,
    StackTrace stackTrace,
  ) {
    final type = switch (error.kind) {
      nexa.NexaHttpFailureKind.canceled => DioExceptionType.cancel,
      nexa.NexaHttpFailureKind.timeout => DioExceptionType.receiveTimeout,
      nexa.NexaHttpFailureKind.network => DioExceptionType.connectionError,
      nexa.NexaHttpFailureKind.invalidRequest ||
      nexa.NexaHttpFailureKind.configuration ||
      nexa.NexaHttpFailureKind.unavailable ||
      nexa.NexaHttpFailureKind.internal => DioExceptionType.unknown,
    };
    return DioException(
      requestOptions: options,
      type: type,
      error: error,
      message: error.message,
      stackTrace: stackTrace,
    );
  }
}
