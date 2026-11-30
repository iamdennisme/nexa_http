import 'dart:typed_data';

import '../transport/native_bindings.dart';
import '../transport/native_transport.dart';
import 'nexa_http_response.dart';

final class NexaHttpClient {
  NexaHttpClient({Duration? timeout, String? userAgent})
    : this.withBindings(timeout: timeout, userAgent: userAgent);

  /// Internal constructor for injecting a fake [NexaHttpBindings] adapter in tests.
  NexaHttpClient.withBindings({
    Duration? timeout,
    String? userAgent,
    NexaHttpBindings? bindings,
  }) : timeout = timeout,
       userAgent = userAgent,
       _transport = NativeTransport(
         timeout: timeout,
         userAgent: userAgent,
         bindings: bindings,
       );

  final Duration? timeout;
  final String? userAgent;
  final NativeTransport _transport;

  Future<NexaHttpResponse> send({
    required String method,
    required Uri uri,
    Map<String, List<String>> headers = const <String, List<String>>{},
    Uint8List? bodyBytes,
    Duration? timeout,
    Future<void>? cancelFuture,
  }) {
    return _transport.send(
      method: method,
      uri: uri,
      headers: headers,
      bodyBytes: bodyBytes,
      timeout: timeout,
      cancelFuture: cancelFuture,
    );
  }

  Future<void> close() => _transport.close();
}
