import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:nexa_http_dio/nexa_http_dio.dart';
import 'package:test/test.dart';

final String _baseUrl =
    Platform.environment['NEXA_HTTP_TEST_BASE_URL'] ?? 'https://httpbin.org';

/// Test-harness retry solely for transient public httpbin.org 502/503/504 responses.
Future<Response<T>> _retryTransientGateway<T>(
  Future<Response<T>> Function() action,
) async {
  for (var attempt = 0; attempt < 3; attempt += 1) {
    try {
      return await action();
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final isTransientGateway =
          status == 502 || status == 503 || status == 504;
      if (!isTransientGateway || attempt == 2) {
        rethrow;
      }
      await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
    }
  }
  throw StateError('Unreachable');
}

void main() {
  group('NexaDioHttpClientAdapter + Dio live httpbin.org integration', () {
    late Dio dio;

    setUp(() {
      dio = Dio(
        BaseOptions(
          baseUrl: _baseUrl,
          receiveTimeout: const Duration(seconds: 20),
          headers: const <String, Object>{'x-dio-default': 'from-dio'},
        ),
      )..httpClientAdapter = NexaDioHttpClientAdapter(
        userAgent: 'nexa-http-dio-test/3.0',
      );
    });

    tearDown(() {
      dio.close(force: true);
    });

    test('Dio handles baseUrl, query params, and default headers', () async {
      final response = await _retryTransientGateway(
        () => dio.get<Map<String, dynamic>>(
          '/get',
          queryParameters: const <String, Object>{'adapter': 'nexa'},
        ),
      );
      expect(response.statusCode, 200);
      final data = response.data!;
      expect((data['args'] as Map<String, dynamic>)['adapter'], 'nexa');
      final headers = data['headers'] as Map<String, dynamic>;
      expect(headers['X-Dio-Default'], 'from-dio');
      expect(headers['User-Agent'], 'nexa-http-dio-test/3.0');
    });

    test('Dio POST JSON body and response parsing', () async {
      final response = await _retryTransientGateway(
        () => dio.post<Map<String, dynamic>>(
          '/post',
          data: const <String, Object>{'hello': 'dio', 'v': 3},
        ),
      );
      expect(response.statusCode, 200);
      final json = response.data!['json'] as Map<String, dynamic>;
      expect(json['hello'], 'dio');
      expect(json['v'], 3);
    });

    test('Dio binary download (/bytes) and CancelToken cancellation', () async {
      final bytesResponse = await _retryTransientGateway(
        () => dio.get<List<int>>(
          '/bytes/1024',
          options: Options(responseType: ResponseType.bytes),
        ),
      );
      expect(bytesResponse.statusCode, 200);
      expect(bytesResponse.data!.length, 1024);

      final cancelToken = CancelToken();
      final pending = dio.get<Object?>('/delay/5', cancelToken: cancelToken);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      cancelToken.cancel('user aborted');
      await expectLater(
        pending,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
    });

    test('Dio receiveTimeout maps to DioExceptionType.receiveTimeout', () async {
      await expectLater(
        () => dio.get<Object?>(
          '/delay/3',
          options: Options(receiveTimeout: const Duration(milliseconds: 400)),
        ),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.receiveTimeout,
          ),
        ),
      );
    });
  });
}
