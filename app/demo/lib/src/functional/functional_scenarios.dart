import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:nexa_http/nexa_http.dart';
import 'package:nexa_http_dio/nexa_http_dio.dart';

enum FunctionalEngineMode {
  compare,
  dioRust,
  dio,
  nexaHttp,
}

enum FunctionalEngine {
  dio,
  dioRust,
  nexaHttp,
}

extension FunctionalEngineLabel on FunctionalEngine {
  String get label => switch (this) {
    FunctionalEngine.dio => 'Dio',
    FunctionalEngine.dioRust => 'Dio (Rust)',
    FunctionalEngine.nexaHttp => 'nexa_http',
  };
}

extension FunctionalEngineModeLabel on FunctionalEngineMode {
  String get label => switch (this) {
    FunctionalEngineMode.compare => 'Compare',
    FunctionalEngineMode.dioRust => 'Dio (Rust)',
    FunctionalEngineMode.dio => 'Dio',
    FunctionalEngineMode.nexaHttp => 'nexa_http',
  };
}

enum ScenarioExpectationKind {
  statusCode,
  redirect,
  exactBytes,
  pngImage,
  timeout,
  canceled,
}

final class FunctionalScenario {
  const FunctionalScenario({
    required this.id,
    required this.name,
    required this.badge,
    required this.method,
    required this.path,
    this.queryParameters = const <String, String>{},
    this.headers = const <String, String>{},
    this.body,
    this.timeout = const Duration(seconds: 15),
    this.cancelAfter,
    required this.expectation,
    this.expectedStatusCode = 200,
    this.expectedByteLength,
  });

  final String id;
  final String name;
  final String badge;
  final String method;
  final String path;
  final Map<String, String> queryParameters;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;
  final Duration? cancelAfter;
  final ScenarioExpectationKind expectation;
  final int expectedStatusCode;
  final int? expectedByteLength;

  Uri resolveUri(String baseUrl) {
    final base = Uri.parse(baseUrl.trim());
    return base.replace(
      path: path,
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
  }
}

const List<FunctionalScenario> kFunctionalScenarios = <FunctionalScenario>[
  FunctionalScenario(
    id: 'get',
    name: 'GET',
    badge: 'GET',
    method: 'GET',
    path: '/get',
    queryParameters: <String, String>{'source': 'demo'},
    headers: <String, String>{
      'accept': 'application/json',
      'x-demo': 'nexa_http',
    },
    expectation: ScenarioExpectationKind.statusCode,
  ),
  FunctionalScenario(
    id: 'post',
    name: 'POST JSON',
    badge: 'POST',
    method: 'POST',
    path: '/post',
    headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
      'x-demo': 'nexa_http',
    },
    body: '{\n  "hello": "nexa_http"\n}',
    expectation: ScenarioExpectationKind.statusCode,
  ),
  FunctionalScenario(
    id: 'put',
    name: 'PUT JSON',
    badge: 'PUT',
    method: 'PUT',
    path: '/put',
    headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
    body: '{\n  "action": "update"\n}',
    expectation: ScenarioExpectationKind.statusCode,
  ),
  FunctionalScenario(
    id: 'patch',
    name: 'PATCH JSON',
    badge: 'PTCH',
    method: 'PATCH',
    path: '/patch',
    headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
    body: '{\n  "patched": true\n}',
    expectation: ScenarioExpectationKind.statusCode,
  ),
  FunctionalScenario(
    id: 'delete',
    name: 'DELETE',
    badge: 'DEL',
    method: 'DELETE',
    path: '/delete',
    expectation: ScenarioExpectationKind.statusCode,
  ),
  FunctionalScenario(
    id: 'head',
    name: 'HEAD',
    badge: 'HEAD',
    method: 'HEAD',
    path: '/get',
    expectation: ScenarioExpectationKind.exactBytes,
    expectedByteLength: 0,
  ),
  FunctionalScenario(
    id: 'headers',
    name: 'Headers',
    badge: 'HDR',
    method: 'GET',
    path: '/headers',
    headers: <String, String>{
      'x-custom-one': 'alpha',
      'user-agent': 'nexa_http_demo/3.0',
    },
    expectation: ScenarioExpectationKind.statusCode,
  ),
  FunctionalScenario(
    id: 'redirect',
    name: 'Redirect',
    badge: '302',
    method: 'GET',
    path: '/redirect/1',
    expectation: ScenarioExpectationKind.redirect,
  ),
  FunctionalScenario(
    id: 'status_204',
    name: 'Status 204',
    badge: '204',
    method: 'GET',
    path: '/status/204',
    expectation: ScenarioExpectationKind.statusCode,
    expectedStatusCode: 204,
  ),
  FunctionalScenario(
    id: 'status_404',
    name: 'Status 404',
    badge: '404',
    method: 'GET',
    path: '/status/404',
    expectation: ScenarioExpectationKind.statusCode,
    expectedStatusCode: 404,
  ),
  FunctionalScenario(
    id: 'status_500',
    name: 'Status 500',
    badge: '500',
    method: 'GET',
    path: '/status/500',
    expectation: ScenarioExpectationKind.statusCode,
    expectedStatusCode: 500,
  ),
  FunctionalScenario(
    id: 'bytes',
    name: 'Binary 4 KB',
    badge: 'BIN',
    method: 'GET',
    path: '/bytes/4096',
    expectation: ScenarioExpectationKind.exactBytes,
    expectedByteLength: 4096,
  ),
  FunctionalScenario(
    id: 'png',
    name: 'PNG Image',
    badge: 'PNG',
    method: 'GET',
    path: '/image/png',
    expectation: ScenarioExpectationKind.pngImage,
  ),
  FunctionalScenario(
    id: 'timeout',
    name: 'Timeout',
    badge: 'TMO',
    method: 'GET',
    path: '/delay/3',
    timeout: Duration(milliseconds: 400),
    expectation: ScenarioExpectationKind.timeout,
  ),
  FunctionalScenario(
    id: 'cancel',
    name: 'Cancel',
    badge: 'CNL',
    method: 'GET',
    path: '/delay/5',
    timeout: Duration(seconds: 15),
    cancelAfter: Duration(milliseconds: 120),
    expectation: ScenarioExpectationKind.canceled,
  ),
];

final class FunctionalRunResult {
  const FunctionalRunResult({
    required this.engine,
    required this.passed,
    required this.elapsed,
    this.statusCode,
    this.finalUrl,
    this.headers = const <String, List<String>>{},
    this.bodyBytes,
    this.errorKind,
    this.errorMessage,
  });

  final FunctionalEngine engine;
  final bool passed;
  final Duration elapsed;
  final int? statusCode;
  final String? finalUrl;
  final Map<String, List<String>> headers;
  final Uint8List? bodyBytes;
  final String? errorKind;
  final String? errorMessage;

  int get byteLength => bodyBytes?.length ?? 0;

  String get shortOutcome {
    if (statusCode != null) {
      return '$statusCode';
    }
    if (errorKind != null) {
      return errorKind!;
    }
    return passed ? 'OK' : 'ERR';
  }

  String? get contentType => headers['content-type']?.lastOrNull;

  bool get isPng {
    final bytes = bodyBytes;
    if (bytes == null || bytes.length < 8) {
      return false;
    }
    return bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
  }
}

final class FunctionalScenarioSnapshot {
  const FunctionalScenarioSnapshot({
    this.dio,
    this.dioRust,
    this.nexaHttp,
    this.isRunning = false,
  });

  final FunctionalRunResult? dio;
  final FunctionalRunResult? dioRust;
  final FunctionalRunResult? nexaHttp;
  final bool isRunning;

  FunctionalRunResult? resultFor(FunctionalEngine engine) => switch (engine) {
    FunctionalEngine.dio => dio,
    FunctionalEngine.dioRust => dioRust,
    FunctionalEngine.nexaHttp => nexaHttp,
  };

  FunctionalScenarioSnapshot copyWith({
    FunctionalRunResult? dio,
    FunctionalRunResult? dioRust,
    FunctionalRunResult? nexaHttp,
    bool? isRunning,
  }) {
    return FunctionalScenarioSnapshot(
      dio: dio ?? this.dio,
      dioRust: dioRust ?? this.dioRust,
      nexaHttp: nexaHttp ?? this.nexaHttp,
      isRunning: isRunning ?? this.isRunning,
    );
  }
}

typedef FunctionalScenarioExecutor =
    Future<FunctionalRunResult> Function({
      required FunctionalEngine engine,
      required FunctionalScenario scenario,
      required Uri uri,
      required String method,
      required Map<String, List<String>> headers,
      Uint8List? bodyBytes,
    });

final class FunctionalScenarioRunner {
  FunctionalScenarioRunner({
    NexaHttpClient Function()? createNexaClient,
  }) : _createNexaClient = createNexaClient;

  final NexaHttpClient Function()? _createNexaClient;
  NexaHttpClient? _nexaClient;
  Dio? _dioDart;
  Dio? _dioRust;

  NexaHttpClient _ensureNexaClient() {
    return _nexaClient ??=
        _createNexaClient?.call() ??
        NexaHttpClient(
          timeout: const Duration(seconds: 15),
          userAgent: 'nexa_http_demo/3.0',
        );
  }

  Dio _ensureDioDart() {
    return _dioDart ??= Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        validateStatus: (_) => true,
        responseType: ResponseType.bytes,
      ),
    );
  }

  Dio _ensureDioRust() {
    return _dioRust ??= Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        validateStatus: (_) => true,
        responseType: ResponseType.bytes,
      ),
    )..httpClientAdapter = NexaDioHttpClientAdapter(
      client:
          _createNexaClient?.call() ??
          NexaHttpClient(
            timeout: const Duration(seconds: 15),
            userAgent: 'nexa_http_demo/3.0',
          ),
    );
  }

  Future<FunctionalRunResult> execute({
    required FunctionalEngine engine,
    required FunctionalScenario scenario,
    required Uri uri,
    required String method,
    required Map<String, List<String>> headers,
    Uint8List? bodyBytes,
  }) {
    return switch (engine) {
      FunctionalEngine.nexaHttp => _runWithNexa(
        scenario: scenario,
        uri: uri,
        method: method,
        headers: headers,
        bodyBytes: bodyBytes,
      ),
      FunctionalEngine.dio => _runWithDio(
        engine: FunctionalEngine.dio,
        dio: _ensureDioDart(),
        scenario: scenario,
        uri: uri,
        method: method,
        headers: headers,
        bodyBytes: bodyBytes,
      ),
      FunctionalEngine.dioRust => _runWithDio(
        engine: FunctionalEngine.dioRust,
        dio: _ensureDioRust(),
        scenario: scenario,
        uri: uri,
        method: method,
        headers: headers,
        bodyBytes: bodyBytes,
      ),
    };
  }

  Future<FunctionalRunResult> _runWithNexa({
    required FunctionalScenario scenario,
    required Uri uri,
    required String method,
    required Map<String, List<String>> headers,
    Uint8List? bodyBytes,
  }) async {
    final client = _ensureNexaClient();
    final cancelCompleter = scenario.cancelAfter != null
        ? Completer<void>()
        : null;
    Timer? cancelTimer;
    if (scenario.cancelAfter != null && cancelCompleter != null) {
      cancelTimer = Timer(scenario.cancelAfter!, () {
        if (!cancelCompleter.isCompleted) {
          cancelCompleter.complete();
        }
      });
    }

    final stopwatch = Stopwatch()..start();
    try {
      final response = await client.send(
        method: method,
        uri: uri,
        headers: headers,
        bodyBytes: bodyBytes,
        timeout: scenario.timeout,
        cancelFuture: cancelCompleter?.future,
      );
      final bytes = await response.body.bytes();
      stopwatch.stop();
      final finalUrl = response.finalUrl?.toString();
      return FunctionalRunResult(
        engine: FunctionalEngine.nexaHttp,
        passed: _evaluateResponse(
          scenario: scenario,
          statusCode: response.statusCode,
          finalUrl: finalUrl,
          bytes: bytes,
        ),
        elapsed: stopwatch.elapsed,
        statusCode: response.statusCode,
        finalUrl: finalUrl,
        headers: response.headers,
        bodyBytes: bytes,
      );
    } on NexaHttpException catch (error) {
      stopwatch.stop();
      final kind = error.kind.name;
      return FunctionalRunResult(
        engine: FunctionalEngine.nexaHttp,
        passed: _evaluateError(scenario: scenario, errorKind: kind),
        elapsed: stopwatch.elapsed,
        errorKind: kind,
        errorMessage: error.message,
      );
    } catch (error) {
      stopwatch.stop();
      return FunctionalRunResult(
        engine: FunctionalEngine.nexaHttp,
        passed: false,
        elapsed: stopwatch.elapsed,
        errorKind: 'error',
        errorMessage: '$error',
      );
    } finally {
      cancelTimer?.cancel();
    }
  }

  Future<FunctionalRunResult> _runWithDio({
    required FunctionalEngine engine,
    required Dio dio,
    required FunctionalScenario scenario,
    required Uri uri,
    required String method,
    required Map<String, List<String>> headers,
    Uint8List? bodyBytes,
  }) async {
    final cancelToken = scenario.cancelAfter != null ? CancelToken() : null;
    Timer? cancelTimer;
    if (scenario.cancelAfter != null && cancelToken != null) {
      cancelTimer = Timer(scenario.cancelAfter!, () {
        if (!cancelToken.isCancelled) {
          cancelToken.cancel('demo_cancel');
        }
      });
    }

    final flatHeaders = <String, Object>{
      for (final entry in headers.entries)
        entry.key: entry.value.length == 1
            ? entry.value.single
            : entry.value,
    };

    final stopwatch = Stopwatch()..start();
    try {
      final response = await dio.requestUri<List<int>>(
        uri,
        data: bodyBytes,
        cancelToken: cancelToken,
        options: Options(
          method: method,
          headers: flatHeaders,
          responseType: ResponseType.bytes,
          receiveTimeout: scenario.timeout,
          sendTimeout: scenario.timeout,
          validateStatus: (_) => true,
        ),
      );
      stopwatch.stop();
      final bytes = Uint8List.fromList(response.data ?? const <int>[]);
      final statusCode = response.statusCode ?? 0;
      final normalizedHeaders = <String, List<String>>{
        for (final entry in response.headers.map.entries)
          entry.key.toLowerCase(): List<String>.unmodifiable(entry.value),
      };
      final String? finalUrl = response.redirects.isNotEmpty
          ? response.redirects.last.location.toString()
          : (response.realUri != uri ? response.realUri.toString() : null);

      return FunctionalRunResult(
        engine: engine,
        passed: _evaluateResponse(
          scenario: scenario,
          statusCode: statusCode,
          finalUrl: finalUrl,
          bytes: bytes,
        ),
        elapsed: stopwatch.elapsed,
        statusCode: statusCode,
        finalUrl: finalUrl,
        headers: normalizedHeaders,
        bodyBytes: bytes,
      );
    } on DioException catch (error) {
      stopwatch.stop();
      final kind = switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => 'timeout',
        DioExceptionType.cancel => 'canceled',
        DioExceptionType.badCertificate => 'tls',
        DioExceptionType.connectionError => 'network',
        _ => error.type.name,
      };
      return FunctionalRunResult(
        engine: engine,
        passed: _evaluateError(scenario: scenario, errorKind: kind),
        elapsed: stopwatch.elapsed,
        errorKind: kind,
        errorMessage: error.message ?? '${error.error ?? error}',
      );
    } catch (error) {
      stopwatch.stop();
      return FunctionalRunResult(
        engine: engine,
        passed: false,
        elapsed: stopwatch.elapsed,
        errorKind: 'error',
        errorMessage: '$error',
      );
    } finally {
      cancelTimer?.cancel();
    }
  }

  static bool _evaluateResponse({
    required FunctionalScenario scenario,
    required int statusCode,
    required String? finalUrl,
    required Uint8List bytes,
  }) {
    return switch (scenario.expectation) {
      ScenarioExpectationKind.statusCode =>
        statusCode == scenario.expectedStatusCode,
      ScenarioExpectationKind.redirect =>
        statusCode == 200 &&
            ((finalUrl?.contains('/get') ?? false) ||
                utf8.decode(bytes, allowMalformed: true).contains('/get')),
      ScenarioExpectationKind.exactBytes =>
        statusCode == scenario.expectedStatusCode &&
            bytes.length == scenario.expectedByteLength,
      ScenarioExpectationKind.pngImage =>
        statusCode == 200 &&
            bytes.length >= 8 &&
            bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4E &&
            bytes[3] == 0x47,
      ScenarioExpectationKind.timeout ||
      ScenarioExpectationKind.canceled => false,
    };
  }

  static bool _evaluateError({
    required FunctionalScenario scenario,
    required String errorKind,
  }) {
    return switch (scenario.expectation) {
      ScenarioExpectationKind.timeout => errorKind == 'timeout',
      ScenarioExpectationKind.canceled => errorKind == 'canceled',
      _ => false,
    };
  }

  Future<void> close() async {
    _dioDart?.close(force: true);
    _dioDart = null;
    _dioRust?.close(force: true);
    _dioRust = null;
    final client = _nexaClient;
    _nexaClient = null;
    if (client != null) {
      await client.close();
    }
  }
}
