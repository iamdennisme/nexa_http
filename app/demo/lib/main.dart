import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:nexa_http/nexa_http.dart';

import 'src/benchmark/benchmark_models.dart';
import 'src/benchmark/benchmark_page.dart';
import 'src/functional/functional_page.dart';
import 'src/functional/functional_scenarios.dart';
import 'src/ui/demo_theme.dart';

const String _exampleBaseUrl = String.fromEnvironment(
  'NEXA_HTTP_DEMO_BASE_URL',
  defaultValue: 'https://httpbin.org',
);
const String _benchmarkScenario = String.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_SCENARIO',
  defaultValue: 'bytes',
);
const int _benchmarkConcurrency = int.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_CONCURRENCY',
  defaultValue: 4,
);
const int _benchmarkTotalRequests = int.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_TOTAL_REQUESTS',
  defaultValue: 12,
);
const int _benchmarkPayloadSize = int.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_PAYLOAD_SIZE',
  defaultValue: 32768,
);
const int _benchmarkWarmupRequests = int.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_WARMUP_REQUESTS',
  defaultValue: 2,
);
const int _benchmarkTimeoutMillis = int.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_TIMEOUT_MS',
  defaultValue: 15000,
);
const bool _autoRunBenchmark = bool.fromEnvironment(
  'NEXA_HTTP_DEMO_AUTO_RUN_BENCHMARK',
  defaultValue: false,
);
const bool _exitAfterBenchmark = bool.fromEnvironment(
  'NEXA_HTTP_DEMO_EXIT_AFTER_BENCHMARK',
  defaultValue: false,
);
const String _benchmarkOutputPath = String.fromEnvironment(
  'NEXA_HTTP_DEMO_BENCHMARK_OUTPUT_PATH',
  defaultValue: '',
);

typedef NexaHttpDemoClientFactory = NexaHttpClient Function();

void main() {
  runApp(
    NexaHttpDemoApp(
      initialSection: _autoRunBenchmark
          ? ExampleDemoSection.performance
          : ExampleDemoSection.functional,
      autoRunBenchmark: _autoRunBenchmark,
      onBenchmarkComplete: _handleBenchmarkComplete,
      onBenchmarkError: _handleBenchmarkError,
    ),
  );
}

enum ExampleDemoSection { functional, performance }

class NexaHttpDemoApp extends StatelessWidget {
  const NexaHttpDemoApp({
    super.key,
    this.createClient,
    this.initialSection = ExampleDemoSection.functional,
    this.initialBenchmarkConfig,
    this.autoRunBenchmark = false,
    this.executeScenario,
    this.executeBenchmark,
    this.onBenchmarkComplete,
    this.onBenchmarkError,
  });

  final NexaHttpDemoClientFactory? createClient;
  final ExampleDemoSection initialSection;
  final BenchmarkConfig? initialBenchmarkConfig;
  final bool autoRunBenchmark;
  final FunctionalScenarioExecutor? executeScenario;
  final BenchmarkExecutionCallback? executeBenchmark;
  final BenchmarkCompleteCallback? onBenchmarkComplete;
  final BenchmarkErrorCallback? onBenchmarkError;

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: const CupertinoThemeData(
        brightness: Brightness.light,
        primaryColor: DemoColors.accent,
        scaffoldBackgroundColor: DemoColors.canvas,
      ),
      home: NexaHttpDemoPage(
        createClient: createClient,
        initialSection: initialSection,
        initialBenchmarkConfig: initialBenchmarkConfig,
        autoRunBenchmark: autoRunBenchmark,
        executeScenario: executeScenario,
        executeBenchmark: executeBenchmark,
        onBenchmarkComplete: onBenchmarkComplete,
        onBenchmarkError: onBenchmarkError,
      ),
    );
  }
}

class NexaHttpDemoPage extends StatefulWidget {
  const NexaHttpDemoPage({
    super.key,
    this.createClient,
    this.initialSection = ExampleDemoSection.functional,
    this.initialBenchmarkConfig,
    this.autoRunBenchmark = false,
    this.executeScenario,
    this.executeBenchmark,
    this.onBenchmarkComplete,
    this.onBenchmarkError,
  });

  final NexaHttpDemoClientFactory? createClient;
  final ExampleDemoSection initialSection;
  final BenchmarkConfig? initialBenchmarkConfig;
  final bool autoRunBenchmark;
  final FunctionalScenarioExecutor? executeScenario;
  final BenchmarkExecutionCallback? executeBenchmark;
  final BenchmarkCompleteCallback? onBenchmarkComplete;
  final BenchmarkErrorCallback? onBenchmarkError;

  @override
  State<NexaHttpDemoPage> createState() => _NexaHttpDemoPageState();
}

class _NexaHttpDemoPageState extends State<NexaHttpDemoPage> {
  late ExampleDemoSection _section;
  late final TextEditingController _baseUrlController;
  String _baseUrl = _exampleBaseUrl;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    _baseUrl = widget.initialBenchmarkConfig?.baseUrl ?? _exampleBaseUrl;
    _baseUrlController = TextEditingController(text: _baseUrl);
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    super.dispose();
  }

  BenchmarkConfig get _benchmarkConfig {
    final override = widget.initialBenchmarkConfig;
    if (override != null) {
      return BenchmarkConfig(
        baseUrl: _baseUrl,
        scenario: override.scenario,
        concurrency: override.concurrency,
        totalRequests: override.totalRequests,
        payloadSize: override.payloadSize,
        warmupRequests: override.warmupRequests,
        timeoutMillis: override.timeoutMillis,
        pair: override.pair,
      );
    }
    return BenchmarkConfig(
      baseUrl: _baseUrl,
      scenario: _benchmarkScenario == 'image'
          ? BenchmarkScenario.image
          : BenchmarkScenario.bytes,
      concurrency: _benchmarkConcurrency,
      totalRequests: _benchmarkTotalRequests,
      payloadSize: _benchmarkPayloadSize,
      warmupRequests: _benchmarkWarmupRequests,
      timeoutMillis: _benchmarkTimeoutMillis,
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: DemoColors.canvas,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            _buildTopBar(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: _section == ExampleDemoSection.functional
                    ? FunctionalPage(
                        baseUrl: _baseUrl,
                        createClient: widget.createClient,
                        executeScenario: widget.executeScenario,
                      )
                    : BenchmarkPage(
                        key: ValueKey<String>(_baseUrl),
                        createClient: widget.createClient,
                        initialConfig: _benchmarkConfig,
                        autoRun: widget.autoRunBenchmark,
                        executeBenchmark: widget.executeBenchmark,
                        onBenchmarkComplete: widget.onBenchmarkComplete,
                        onBenchmarkError: widget.onBenchmarkError,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DemoColors.surface,
        border: Border(bottom: BorderSide(color: DemoColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 680;
            return Row(
              children: <Widget>[
                const Text(
                  'nexa_http',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: DemoColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 6),
                const DemoPill(
                  label: 'v3',
                  foreground: DemoColors.secondary,
                  background: DemoColors.subtleSurface,
                ),
                const Spacer(),
                CupertinoSlidingSegmentedControl<ExampleDemoSection>(
                  groupValue: _section,
                  children: const <ExampleDemoSection, Widget>{
                    ExampleDemoSection.functional: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      child: Text(
                        'Functional',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ExampleDemoSection.performance: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      child: Text(
                        'Performance',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  },
                  onValueChanged: (value) {
                    if (value != null) {
                      setState(() => _section = value);
                    }
                  },
                ),
                const Spacer(),
                if (!compact)
                  SizedBox(
                    width: 210,
                    child: CupertinoTextField(
                      controller: _baseUrlController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: '.SF Mono',
                        color: DemoColors.secondary,
                      ),
                      decoration: BoxDecoration(
                        color: DemoColors.subtleSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: DemoColors.border),
                      ),
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (value) {
                        final trimmed = value.trim();
                        if (trimmed.isNotEmpty) {
                          setState(() => _baseUrl = trimmed);
                        }
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

void _handleBenchmarkComplete(
  BenchmarkConfig config,
  BenchmarkMetrics dartMetrics,
  BenchmarkMetrics nexaMetrics,
) {
  final payload = jsonEncode(
    buildBenchmarkSuccessPayload(
      config: config,
      dartMetrics: dartMetrics,
      nexaMetrics: nexaMetrics,
    ),
  );

  _writeBenchmarkPayload(payload);
  stdout.writeln('NEXA_HTTP_BENCHMARK_RESULT=$payload');

  if (_exitAfterBenchmark) {
    unawaited(Future<void>.delayed(Duration.zero, () => exit(0)));
  }
}

void _handleBenchmarkError(Object error) {
  final payload = jsonEncode(<String, Object?>{
    'status': 'error',
    'error': '$error',
  });

  _writeBenchmarkPayload(payload);
  stderr.writeln('NEXA_HTTP_BENCHMARK_RESULT=$payload');

  if (_exitAfterBenchmark) {
    unawaited(Future<void>.delayed(Duration.zero, () => exit(1)));
  }
}

void _writeBenchmarkPayload(String payload) {
  if (_benchmarkOutputPath.trim().isEmpty) {
    return;
  }

  final outputFile = File(_benchmarkOutputPath.trim());
  outputFile.parent.createSync(recursive: true);
  outputFile.writeAsStringSync(payload);
}

Map<String, Object?> buildBenchmarkSuccessPayload({
  required BenchmarkConfig config,
  required BenchmarkMetrics dartMetrics,
  required BenchmarkMetrics nexaMetrics,
}) {
  final orderedResults = <BenchmarkMetrics>[dartMetrics, nexaMetrics]..sort(
    (left, right) => (left.runOrderIndex ?? 999).compareTo(
      right.runOrderIndex ?? 999,
    ),
  );

  return <String, Object?>{
    'status': 'success',
    'config': <String, Object?>{
      'baseUrl': config.baseUrl,
      'pair': config.pair.name,
      'scenario': config.scenario.name,
      'concurrency': config.concurrency,
      'totalRequests': config.totalRequests,
      'payloadSize': config.payloadSize,
      'warmupRequests': config.warmupRequests,
      'timeoutMillis': config.timeoutMillis,
    },
    'runOrder': orderedResults
        .map((metrics) => metrics.transportLabel)
        .toList(growable: false),
    'results': orderedResults
        .map(_benchmarkMetricsToJson)
        .toList(growable: false),
    'comparison': <String, double>{
      'averageLatencyPercent': _percentDelta(
        baseline: dartMetrics.averageLatency.inMicroseconds.toDouble(),
        candidate: nexaMetrics.averageLatency.inMicroseconds.toDouble(),
        lowerIsBetter: true,
      ),
      'throughputPercent': _percentDelta(
        baseline: dartMetrics.megabytesPerSecond,
        candidate: nexaMetrics.megabytesPerSecond,
        lowerIsBetter: false,
      ),
      'requestsPerSecondPercent': _percentDelta(
        baseline: dartMetrics.requestsPerSecond,
        candidate: nexaMetrics.requestsPerSecond,
        lowerIsBetter: false,
      ),
    },
  };
}

Map<String, Object?> _benchmarkMetricsToJson(BenchmarkMetrics metrics) {
  return <String, Object?>{
    'transportLabel': metrics.transportLabel,
    'runOrderIndex': metrics.runOrderIndex,
    'totalDurationMillis': metrics.totalDuration.inMilliseconds,
    'firstRequestLatencyMillis': metrics.firstRequestLatency.inMilliseconds,
    'successCount': metrics.successCount,
    'failureCount': metrics.failureCount,
    'failureBreakdown': metrics.failureBreakdown,
    'totalBytes': metrics.totalBytes,
    'averageLatencyMillis': metrics.averageLatency.inMilliseconds,
    'postWarmupAverageLatencyMillis':
        metrics.postWarmupAverageLatency.inMilliseconds,
    'p50LatencyMillis': metrics.p50Latency.inMilliseconds,
    'p95LatencyMillis': metrics.p95Latency.inMilliseconds,
    'p99LatencyMillis': metrics.p99Latency.inMilliseconds,
    'maxLatencyMillis': metrics.maxLatency.inMilliseconds,
    'requestsPerSecond': metrics.requestsPerSecond,
    'megabytesPerSecond': metrics.megabytesPerSecond,
  };
}

double _percentDelta({
  required double baseline,
  required double candidate,
  required bool lowerIsBetter,
}) {
  if (baseline == 0) {
    return 0;
  }
  final raw = (candidate - baseline) / baseline * 100;
  return lowerIsBetter ? -raw : raw;
}
