import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../api/nexa_http_exception.dart';

final class NativeErrorDecoder {
  const NativeErrorDecoder._();

  static NexaHttpException canceled({required String stage, Uri? uri}) {
    return NexaHttpException(
      kind: NexaHttpFailureKind.canceled,
      message: 'The request was canceled.',
      uri: uri,
      diagnostics: <String, Object?>{'stage': stage},
    );
  }

  static NexaHttpException unavailable({
    required String message,
    required String stage,
    Uri? uri,
    Object? error,
    Map<String, Object?>? diagnostics,
  }) {
    return NexaHttpException(
      kind: NexaHttpFailureKind.unavailable,
      message: message,
      uri: uri,
      diagnostics: <String, Object?>{
        'stage': stage,
        ...?diagnostics,
        if (error != null) 'error_type': error.runtimeType.toString(),
        if (error != null) 'error': error.toString(),
      },
    );
  }

  static NexaHttpException internal({
    required String message,
    required String stage,
    Uri? uri,
    Object? error,
    Map<String, Object?>? diagnostics,
  }) {
    return NexaHttpException(
      kind: NexaHttpFailureKind.internal,
      message: message,
      uri: uri,
      diagnostics: <String, Object?>{
        'stage': stage,
        ...?diagnostics,
        if (error != null) 'error_type': error.runtimeType.toString(),
        if (error != null) 'error': error.toString(),
      },
    );
  }

  static NexaHttpException decodeJsonPointer(
    Pointer<Char> errorPointer, {
    required String stage,
    required String fallbackNativeCode,
    required NexaHttpFailureKind nullPointerKind,
    required String nullPointerMessage,
  }) {
    if (errorPointer == nullptr) {
      return NexaHttpException(
        kind: nullPointerKind,
        message: nullPointerMessage,
        diagnostics: <String, Object?>{
          'stage': stage,
          'native_code': fallbackNativeCode,
        },
      );
    }

    try {
      final decoded = jsonDecode(errorPointer.cast<Utf8>().toDartString());
      if (decoded is! Map) {
        return internal(
          message:
              'The nexa_http native library returned an invalid error payload.',
          stage: stage,
          diagnostics: <String, Object?>{'native_code': fallbackNativeCode},
        );
      }
      return decodeMap(Map<String, Object?>.from(decoded));
    } on Object catch (error) {
      return internal(
        message:
            'The nexa_http native library returned a malformed error payload.',
        stage: stage,
        error: error,
        diagnostics: <String, Object?>{'native_code': fallbackNativeCode},
      );
    }
  }

  static NexaHttpException decodeMap(Map<String, Object?> payload) {
    final code = payload['code'];
    final message = payload['message'];
    if (code is! String || message is! String) {
      return internal(
        message:
            'The nexa_http native library returned an incomplete error payload.',
        stage: 'native_error_decode',
        diagnostics: <String, Object?>{'payload': payload},
      );
    }

    final rawDetails = payload['details'];
    final details = rawDetails is Map
        ? rawDetails.map(
            (key, value) => MapEntry<String, Object?>('$key', value),
          )
        : null;
    final isTimeout = payload['is_timeout'] == true;
    final innerCode = details?['native_code'];
    final effectiveCode = innerCode is String ? innerCode : code;
    final diagnostics = <String, Object?>{
      if (innerCode is String) 'native_envelope_code': code,
      'native_code': effectiveCode,
      if (isTimeout) 'native_is_timeout': true,
      ...?details,
    };

    final rawUri = payload['uri'];
    Uri? uri;
    if (rawUri is String && rawUri.isNotEmpty) {
      try {
        uri = Uri.parse(rawUri);
      } on FormatException catch (error) {
        return internal(
          message: 'The nexa_http native library returned an invalid error URI.',
          stage: 'native_error_uri_decode',
          error: error,
          diagnostics: diagnostics,
        );
      }
    }

    return NexaHttpException(
      kind: _mapKind(code: effectiveCode, isTimeout: isTimeout),
      message: message,
      uri: uri,
      diagnostics: diagnostics,
    );
  }

  static NexaHttpFailureKind _mapKind({
    required String code,
    required bool isTimeout,
  }) {
    if (isTimeout || code == 'timeout') {
      return NexaHttpFailureKind.timeout;
    }

    return switch (code) {
      'canceled' => NexaHttpFailureKind.canceled,
      'network' => NexaHttpFailureKind.network,
      'invalid_request' => NexaHttpFailureKind.invalidRequest,
      'invalid_config' || 'invalid_proxy' => NexaHttpFailureKind.configuration,
      _ => NexaHttpFailureKind.internal,
    };
  }
}
