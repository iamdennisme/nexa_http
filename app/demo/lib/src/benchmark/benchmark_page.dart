import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:nexa_http/nexa_http.dart';

import '../ui/demo_theme.dart';
import 'benchmark_models.dart';
import 'benchmark_runner.dart';

typedef BenchmarkCompleteCallback =
    void Function(
      BenchmarkConfig config,
      BenchmarkMetrics dartMetrics,
      BenchmarkMetrics nexaMetrics,
    );
typedef BenchmarkErrorCallback = void Function(Object error);
typedef BenchmarkExecutionCallback =
    Future<BenchmarkExecutionResult> Function(BenchmarkConfig config);

class BenchmarkPage extends StatefulWidget {
  const BenchmarkPage({
    super.key,
    required this.initialConfig,
    this.createClient,
    this.autoRun = false,
    this.executeBenchmark,
    this.onBenchmarkComplete,
    this.onBenchmarkError,
  });

  final BenchmarkConfig initialConfig;
  final NexaHttpClient Function()? createClient;
  final bool autoRun;
  final BenchmarkExecutionCallback? executeBenchmark;
  final BenchmarkCompleteCallback? onBenchmarkComplete;
  final BenchmarkErrorCallback? onBenchmarkError;

  @override
  State<BenchmarkPage> createState() => _BenchmarkPageState();
}

class _BenchmarkPageState extends State<BenchmarkPage> {
  late final TextEditingController _concurrencyController;
  late final TextEditingController _totalRequestsController;
  late final TextEditingController _payloadSizeController;
  late final TextEditingController _warmupController;
  late final TextEditingController _timeoutController;

  late BenchmarkPair _pair;
  late BenchmarkScenario _scenario;
  bool _isRunning = false;
  BenchmarkMetrics? _baselineMetrics;
  BenchmarkMetrics? _candidateMetrics;
  String? _errorText;
  bool _didScheduleAutoRun = false;

  @override
  void initState() {
    super.initState();
    final config = widget.initialConfig;
    _pair = config.pair;
    _scenario = config.scenario;
    _concurrencyController = TextEditingController(
      text: '${config.concurrency}',
    );
    _totalRequestsController = TextEditingController(
      text: '${config.totalRequests}',
    );
    _payloadSizeController = TextEditingController(
      text: '${config.payloadSize}',
    );
    _warmupController = TextEditingController(text: '${config.warmupRequests}');
    _timeoutController = TextEditingController(text: '${config.timeoutMillis}');

    if (widget.autoRun) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _didScheduleAutoRun) {
          return;
        }
        _didScheduleAutoRun = true;
        unawaited(_runBenchmark());
      });
    }
  }

  @override
  void dispose() {
    _concurrencyController.dispose();
    _totalRequestsController.dispose();
    _payloadSizeController.dispose();
    _warmupController.dispose();
    _timeoutController.dispose();
    super.dispose();
  }

  Future<void> _runBenchmark() async {
    final config = _parseConfig();
    if (config == null) {
      return;
    }

    setState(() {
      _isRunning = true;
      _errorText = null;
      _baselineMetrics = null;
      _candidateMetrics = null;
    });

    try {
      final result = widget.executeBenchmark != null
          ? await widget.executeBenchmark!(config)
          : await _executeDefaultBenchmark(config);

      if (!mounted) {
        return;
      }

      setState(() {
        _baselineMetrics = result.baselineMetrics;
        _candidateMetrics = result.candidateMetrics;
      });
      widget.onBenchmarkComplete?.call(
        config,
        result.baselineMetrics,
        result.candidateMetrics,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorText = '$error';
      });
      widget.onBenchmarkError?.call(error);
    } finally {
      if (mounted) {
        setState(() {
          _isRunning = false;
        });
      }
    }
  }

  Future<BenchmarkExecutionResult> _executeDefaultBenchmark(
    BenchmarkConfig config,
  ) async {
    const runner = BenchmarkRunner();
    final nexaClient =
        widget.createClient?.call() ??
        NexaHttpClient(
          timeout: config.timeout,
          userAgent: 'nexa_http_demo/benchmark',
        );

    final BenchmarkTransport baselineTransport;
    final BenchmarkTransport candidateTransport;
    switch (config.pair) {
      case BenchmarkPair.dioVsDioRust:
        baselineTransport = DioBenchmarkTransport();
        candidateTransport = DioRustBenchmarkTransport(client: nexaClient);
      case BenchmarkPair.dartVsNexa:
        baselineTransport = DartHttpClientBenchmarkTransport();
        candidateTransport = NexaHttpBenchmarkTransport(client: nexaClient);
    }

    final baselineMetrics = (await runner.run(
      config: config,
      transport: baselineTransport,
    )).withRunOrderIndex(0);
    final candidateMetrics = (await runner.run(
      config: config,
      transport: candidateTransport,
    )).withRunOrderIndex(1);

    return BenchmarkExecutionResult(
      dartMetrics: baselineMetrics,
      nexaMetrics: candidateMetrics,
    );
  }

  BenchmarkConfig? _parseConfig() {
    final baseUrl = widget.initialConfig.baseUrl.trim();
    final uri = Uri.tryParse(baseUrl);
    final concurrency = int.tryParse(_concurrencyController.text.trim());
    final totalRequests = int.tryParse(_totalRequestsController.text.trim());
    final payloadSize = int.tryParse(_payloadSizeController.text.trim());
    final warmupRequests = int.tryParse(_warmupController.text.trim());
    final timeoutMillis = int.tryParse(_timeoutController.text.trim());

    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      setState(() => _errorText = 'Invalid base URL');
      return null;
    }
    if (concurrency == null ||
        concurrency <= 0 ||
        totalRequests == null ||
        totalRequests <= 0 ||
        payloadSize == null ||
        payloadSize <= 0 ||
        warmupRequests == null ||
        warmupRequests < 0 ||
        timeoutMillis == null ||
        timeoutMillis <= 0) {
      setState(() => _errorText = 'Invalid numeric parameter');
      return null;
    }

    return BenchmarkConfig(
      baseUrl: baseUrl,
      scenario: _scenario,
      concurrency: concurrency,
      totalRequests: totalRequests,
      payloadSize: payloadSize,
      warmupRequests: warmupRequests,
      timeoutMillis: timeoutMillis,
      pair: _pair,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: <Widget>[
        _buildControlsCard(),
        if (_errorText != null) ...<Widget>[
          const SizedBox(height: 12),
          DemoPanel(
            color: DemoColors.failSoft,
            borderColor: DemoColors.fail.withValues(alpha: 0.3),
            child: Text(
              _errorText!,
              style: const TextStyle(
                fontSize: 12.5,
                color: DemoColors.fail,
                fontFamily: '.SF Mono',
              ),
            ),
          ),
        ],
        if (_baselineMetrics != null && _candidateMetrics != null) ...<Widget>[
          const SizedBox(height: 12),
          _DeltaStrip(
            baseline: _baselineMetrics!,
            candidate: _candidateMetrics!,
          ),
          const SizedBox(height: 12),
          _LatencyComparisonBars(
            baseline: _baselineMetrics!,
            candidate: _candidateMetrics!,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 680) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: _MetricsTableCard(
                        metrics: _baselineMetrics!,
                        accentColor: const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetricsTableCard(
                        metrics: _candidateMetrics!,
                        accentColor: DemoColors.accent,
                      ),
                    ),
                  ],
                );
              }
              return Column(
                children: <Widget>[
                  _MetricsTableCard(
                    metrics: _baselineMetrics!,
                    accentColor: const Color(0xFF64748B),
                  ),
                  const SizedBox(height: 12),
                  _MetricsTableCard(
                    metrics: _candidateMetrics!,
                    accentColor: DemoColors.accent,
                  ),
                ],
              );
            },
          ),
        ] else if (!_isRunning) ...<Widget>[
          const SizedBox(height: 12),
          const DemoPanel(
            padding: EdgeInsets.symmetric(vertical: 44),
            child: Center(
              child: Text(
                '—',
                style: TextStyle(fontSize: 18, color: DemoColors.muted),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildControlsCard() {
    return DemoPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              CupertinoSlidingSegmentedControl<BenchmarkPair>(
                groupValue: _pair,
                children: <BenchmarkPair, Widget>{
                  for (final pair in BenchmarkPair.values)
                    pair: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Text(
                        pair.label,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                },
                onValueChanged: (value) {
                  if (value != null) {
                    setState(() => _pair = value);
                  }
                },
              ),
              CupertinoSlidingSegmentedControl<BenchmarkScenario>(
                groupValue: _scenario,
                children: const <BenchmarkScenario, Widget>{
                  BenchmarkScenario.bytes: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text(
                      'Bytes',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  BenchmarkScenario.image: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text(
                      'PNG',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                },
                onValueChanged: (value) {
                  if (value != null) {
                    setState(() => _scenario = value);
                  }
                },
              ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                minimumSize: Size.zero,
                color: DemoColors.ink,
                borderRadius: BorderRadius.circular(8),
                onPressed: _isRunning ? null : _runBenchmark,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_isRunning) ...<Widget>[
                      const CupertinoActivityIndicator(
                        radius: 6.5,
                        color: CupertinoColors.white,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      _isRunning ? 'Running' : 'Run Benchmark',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _CompactNumberField(
                label: 'Concurrency',
                controller: _concurrencyController,
              ),
              _CompactNumberField(
                label: 'Requests',
                controller: _totalRequestsController,
              ),
              _CompactNumberField(
                label: 'Warmup',
                controller: _warmupController,
              ),
              _CompactNumberField(
                label: 'Bytes',
                controller: _payloadSizeController,
                enabled: _scenario == BenchmarkScenario.bytes,
              ),
              _CompactNumberField(
                label: 'Timeout (ms)',
                controller: _timeoutController,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeltaStrip extends StatelessWidget {
  const _DeltaStrip({required this.baseline, required this.candidate});

  final BenchmarkMetrics baseline;
  final BenchmarkMetrics candidate;

  @override
  Widget build(BuildContext context) {
    final latencyDelta = _percentDelta(
      baseline: baseline.averageLatency.inMicroseconds.toDouble(),
      candidate: candidate.averageLatency.inMicroseconds.toDouble(),
      lowerIsBetter: true,
    );
    final throughputDelta = _percentDelta(
      baseline: baseline.megabytesPerSecond,
      candidate: candidate.megabytesPerSecond,
      lowerIsBetter: false,
    );
    final rpsDelta = _percentDelta(
      baseline: baseline.requestsPerSecond,
      candidate: candidate.requestsPerSecond,
      lowerIsBetter: false,
    );

    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiTile(
            label: 'Avg Latency',
            value: '${candidate.averageLatency.inMilliseconds} ms',
            delta: latencyDelta,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _KpiTile(
            label: 'Throughput',
            value: _formatThroughput(candidate.megabytesPerSecond),
            delta: throughputDelta,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _KpiTile(
            label: 'Req / s',
            value: candidate.requestsPerSecond.toStringAsFixed(2),
            delta: rpsDelta,
          ),
        ),
      ],
    );
  }

  static double _percentDelta({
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
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.delta,
  });

  final String label;
  final String value;
  final double delta;

  @override
  Widget build(BuildContext context) {
    final positive = delta >= 0;
    final formatted = '${positive ? '+' : ''}${delta.toStringAsFixed(1)}%';
    return DemoPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: DemoColors.secondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              DemoPill(
                label: formatted,
                foreground: positive ? DemoColors.pass : DemoColors.fail,
                background: positive
                    ? DemoColors.passSoft
                    : DemoColors.failSoft,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: DemoColors.ink,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _LatencyComparisonBars extends StatelessWidget {
  const _LatencyComparisonBars({
    required this.baseline,
    required this.candidate,
  });

  final BenchmarkMetrics baseline;
  final BenchmarkMetrics candidate;

  @override
  Widget build(BuildContext context) {
    final rows = <({String label, int baseMs, int candMs})>[
      (
        label: 'First',
        baseMs: baseline.firstRequestLatency.inMilliseconds,
        candMs: candidate.firstRequestLatency.inMilliseconds,
      ),
      (
        label: 'P50',
        baseMs: baseline.p50Latency.inMilliseconds,
        candMs: candidate.p50Latency.inMilliseconds,
      ),
      (
        label: 'Avg',
        baseMs: baseline.averageLatency.inMilliseconds,
        candMs: candidate.averageLatency.inMilliseconds,
      ),
      (
        label: 'P95',
        baseMs: baseline.p95Latency.inMilliseconds,
        candMs: candidate.p95Latency.inMilliseconds,
      ),
      (
        label: 'P99',
        baseMs: baseline.p99Latency.inMilliseconds,
        candMs: candidate.p99Latency.inMilliseconds,
      ),
    ];
    final maxMs = math.max(
      1,
      rows.fold<int>(
        1,
        (current, row) => math.max(current, math.max(row.baseMs, row.candMs)),
      ),
    );

    return DemoPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text(
                'Latency (ms)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: DemoColors.ink,
                ),
              ),
              const Spacer(),
              _LegendDot(
                color: const Color(0xFF94A3B8),
                label: baseline.transportLabel,
              ),
              const SizedBox(width: 12),
              _LegendDot(
                color: DemoColors.accent,
                label: candidate.transportLabel,
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final row in rows) ...<Widget>[
            _PairedBarRow(
              label: row.label,
              baseMs: row.baseMs,
              candMs: row.candMs,
              maxMs: maxMs,
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: DemoColors.secondary,
          ),
        ),
      ],
    );
  }
}

class _PairedBarRow extends StatelessWidget {
  const _PairedBarRow({
    required this.label,
    required this.baseMs,
    required this.candMs,
    required this.maxMs,
  });

  final String label;
  final int baseMs;
  final int candMs;
  final int maxMs;

  @override
  Widget build(BuildContext context) {
    final baseFactor = (baseMs / maxMs).clamp(0.02, 1.0);
    final candFactor = (candMs / maxMs).clamp(0.02, 1.0);

    return Row(
      children: <Widget>[
        SizedBox(
          width: 44,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: DemoColors.secondary,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FractionallySizedBox(
                widthFactor: baseFactor,
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: const Color(0xFF94A3B8),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              FractionallySizedBox(
                widthFactor: candFactor,
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: DemoColors.accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 112,
          child: Text(
            '$baseMs / $candMs ms',
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 11.5,
              color: DemoColors.ink,
              fontFeatures: kTabularFigures,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricsTableCard extends StatelessWidget {
  const _MetricsTableCard({
    required this.metrics,
    required this.accentColor,
  });

  final BenchmarkMetrics metrics;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return DemoPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                metrics.transportLabel,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: DemoColors.ink,
                ),
              ),
              const Spacer(),
              DemoPill(
                label: '${metrics.successCount}/${metrics.totalRequests}',
                foreground: metrics.failureCount == 0
                    ? DemoColors.pass
                    : DemoColors.warn,
                background: metrics.failureCount == 0
                    ? DemoColors.passSoft
                    : DemoColors.warnSoft,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _TableRow(
            label: 'Total Duration',
            value: '${metrics.totalDuration.inMilliseconds} ms',
          ),
          _TableRow(
            label: 'Req / s',
            value: metrics.requestsPerSecond.toStringAsFixed(2),
          ),
          _TableRow(
            label: 'Throughput',
            value: _formatThroughput(metrics.megabytesPerSecond),
          ),
          _TableRow(
            label: 'First Request',
            value: '${metrics.firstRequestLatency.inMilliseconds} ms',
          ),
          _TableRow(
            label: 'Post-warmup Avg',
            value: '${metrics.postWarmupAverageLatency.inMilliseconds} ms',
          ),
          _TableRow(
            label: 'P50 / P95 / P99',
            value:
                '${metrics.p50Latency.inMilliseconds} / '
                '${metrics.p95Latency.inMilliseconds} / '
                '${metrics.p99Latency.inMilliseconds} ms',
          ),
          _TableRow(
            label: 'Bytes Received',
            value: formatBytesCompact(metrics.totalBytes),
          ),
          if (metrics.failureCount > 0)
            _TableRow(
              label: 'Failures',
              value: '${metrics.failureCount} (${metrics.failureBreakdown.entries.map((e) => '${e.key}:${e.value}').join(', ')})',
            ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: DemoColors.secondary,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: DemoColors.ink,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatThroughput(double mibPerSec) {
  if (mibPerSec < 0.1) {
    return '${(mibPerSec * 1024).toStringAsFixed(1)} KB/s';
  }
  return '${mibPerSec.toStringAsFixed(2)} MiB/s';
}

class _CompactNumberField extends StatelessWidget {
  const _CompactNumberField({
    required this.label,
    required this.controller,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: DemoColors.secondary,
            ),
          ),
          const SizedBox(height: 4),
          CupertinoTextField(
            controller: controller,
            enabled: enabled,
            keyboardType: TextInputType.number,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            style: TextStyle(
              fontSize: 12.5,
              color: enabled ? DemoColors.ink : DemoColors.muted,
              fontFeatures: kTabularFigures,
            ),
            decoration: BoxDecoration(
              color: DemoColors.subtleSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DemoColors.border),
            ),
          ),
        ],
      ),
    );
  }
}
