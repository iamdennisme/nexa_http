import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nexa_http_demo/main.dart';
import 'package:nexa_http_demo/src/benchmark/benchmark_models.dart';
import 'package:nexa_http_demo/src/functional/functional_scenarios.dart';

void main() {
  testWidgets('renders Functional and Performance tabs cleanly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const NexaHttpDemoApp());
    await tester.pump();

    expect(find.text('nexa_http'), findsWidgets);
    expect(find.text('Functional'), findsOneWidget);
    expect(find.text('Performance'), findsOneWidget);
    expect(find.text('Compare'), findsOneWidget);
    expect(find.text('Run All'), findsOneWidget);
    expect(find.text('GET'), findsWidgets);
    expect(find.text('POST JSON'), findsOneWidget);
  });

  testWidgets('runs selected scenario in Compare mode (Dio vs Dio Rust)', (
    WidgetTester tester,
  ) async {
    final invokedEngines = <FunctionalEngine>[];

    await tester.pumpWidget(
      NexaHttpDemoApp(
        executeScenario: ({
          required engine,
          required scenario,
          required uri,
          required method,
          required headers,
          bodyBytes,
        }) async {
          invokedEngines.add(engine);
          return FunctionalRunResult(
            engine: engine,
            passed: true,
            elapsed: Duration(
              milliseconds: engine == FunctionalEngine.dio ? 180 : 120,
            ),
            statusCode: 200,
            headers: const <String, List<String>>{
              'content-type': <String>['application/json'],
            },
            bodyBytes: Uint8List.fromList(utf8.encode('{"ok":true}')),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();

    expect(invokedEngines, <FunctionalEngine>[
      FunctionalEngine.dio,
      FunctionalEngine.dioRust,
    ]);
    expect(find.text('PASS · 200'), findsNWidgets(2));
    expect(find.text('180 ms'), findsOneWidget);
    expect(find.text('120 ms'), findsOneWidget);
  });

  testWidgets('switches to Performance tab with Dio vs Dio (Rust) default', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const NexaHttpDemoApp());
    await tester.pump();

    await tester.tap(find.text('Performance'));
    await tester.pumpAndSettle();

    expect(find.text('Dio vs Dio (Rust)'), findsOneWidget);
    expect(find.text('Dart vs nexa_http'), findsOneWidget);
    expect(find.text('Bytes'), findsWidgets);
    expect(find.text('PNG'), findsOneWidget);
    expect(find.text('Run Benchmark'), findsOneWidget);
  });

  testWidgets('renders Performance comparison bars and metrics cards', (
    WidgetTester tester,
  ) async {
    const config = BenchmarkConfig(
      baseUrl: 'https://httpbin.org',
      scenario: BenchmarkScenario.bytes,
      concurrency: 4,
      totalRequests: 12,
      payloadSize: 2048,
      warmupRequests: 2,
      timeoutMillis: 3000,
      pair: BenchmarkPair.dioVsDioRust,
    );
    final dioMetrics = BenchmarkMetrics.fromSamples(
      transportLabel: 'Dio',
      totalDuration: const Duration(milliseconds: 250),
      firstRequestLatency: const Duration(milliseconds: 45),
      runOrderIndex: 0,
      samples: const <BenchmarkSample>[
        BenchmarkSample(
          latency: Duration(milliseconds: 20),
          bytesReceived: 1024,
          isSuccess: true,
        ),
      ],
    );
    final dioRustMetrics = BenchmarkMetrics.fromSamples(
      transportLabel: 'Dio (Rust)',
      totalDuration: const Duration(milliseconds: 180),
      firstRequestLatency: const Duration(milliseconds: 25),
      runOrderIndex: 1,
      samples: const <BenchmarkSample>[
        BenchmarkSample(
          latency: Duration(milliseconds: 12),
          bytesReceived: 1024,
          isSuccess: true,
        ),
      ],
    );

    await tester.pumpWidget(
      NexaHttpDemoApp(
        initialSection: ExampleDemoSection.performance,
        autoRunBenchmark: true,
        initialBenchmarkConfig: config,
        executeBenchmark: (receivedConfig) async {
          expect(receivedConfig.pair, BenchmarkPair.dioVsDioRust);
          return BenchmarkExecutionResult(
            dartMetrics: dioMetrics,
            nexaMetrics: dioRustMetrics,
          );
        },
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Latency (ms)'), findsOneWidget);
    expect(find.text('Dio'), findsWidgets);
    expect(find.text('Dio (Rust)'), findsWidgets);
    expect(find.text('First Request'), findsNWidgets(2));
    expect(find.text('Post-warmup Avg'), findsNWidgets(2));
    expect(find.text('P50 / P95 / P99'), findsNWidgets(2));
  });
}
