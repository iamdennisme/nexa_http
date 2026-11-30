import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:nexa_http/nexa_http.dart';

import '../ui/demo_theme.dart';
import 'functional_scenarios.dart';

class FunctionalPage extends StatefulWidget {
  const FunctionalPage({
    super.key,
    required this.baseUrl,
    this.createClient,
    this.executeScenario,
  });

  final String baseUrl;
  final NexaHttpClient Function()? createClient;
  final FunctionalScenarioExecutor? executeScenario;

  @override
  State<FunctionalPage> createState() => _FunctionalPageState();
}

class _FunctionalPageState extends State<FunctionalPage> {
  static const List<String> _methods = <String>[
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'HEAD',
  ];

  late final FunctionalScenarioRunner _runner;
  late final TextEditingController _urlController;
  late final TextEditingController _headersController;
  late final TextEditingController _bodyController;

  FunctionalEngineMode _engineMode = FunctionalEngineMode.compare;
  FunctionalEngine _inspectedEngine = FunctionalEngine.dioRust;
  int _selectedIndex = 0;
  String _method = 'GET';
  bool _showRequestEditor = false;
  bool _showResponseHeaders = false;
  bool _isRunningAll = false;

  final Map<String, FunctionalScenarioSnapshot> _snapshots =
      <String, FunctionalScenarioSnapshot>{};

  FunctionalScenario get _selectedScenario =>
      kFunctionalScenarios[_selectedIndex];

  @override
  void initState() {
    super.initState();
    _runner = FunctionalScenarioRunner(createNexaClient: widget.createClient);
    _urlController = TextEditingController();
    _headersController = TextEditingController();
    _bodyController = TextEditingController();
    _syncEditorToScenario(_selectedScenario);
  }

  @override
  void didUpdateWidget(covariant FunctionalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baseUrl != widget.baseUrl) {
      _urlController.text = _selectedScenario
          .resolveUri(widget.baseUrl)
          .toString();
    }
  }

  @override
  void dispose() {
    unawaited(_runner.close());
    _urlController.dispose();
    _headersController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _syncEditorToScenario(FunctionalScenario scenario) {
    _method = scenario.method;
    _urlController.text = scenario.resolveUri(widget.baseUrl).toString();
    _headersController.text = scenario.headers.entries
        .map((entry) => '${entry.key}: ${entry.value}')
        .join('\n');
    _bodyController.text = scenario.body ?? '';
  }

  void _selectScenario(int index) {
    setState(() {
      _selectedIndex = index;
      _syncEditorToScenario(kFunctionalScenarios[index]);
    });
  }

  List<FunctionalEngine> get _activeEngines => switch (_engineMode) {
    FunctionalEngineMode.compare => const <FunctionalEngine>[
      FunctionalEngine.dio,
      FunctionalEngine.dioRust,
    ],
    FunctionalEngineMode.dio => const <FunctionalEngine>[FunctionalEngine.dio],
    FunctionalEngineMode.dioRust => const <FunctionalEngine>[
      FunctionalEngine.dioRust,
    ],
    FunctionalEngineMode.nexaHttp => const <FunctionalEngine>[
      FunctionalEngine.nexaHttp,
    ],
  };

  Future<void> _runSelected() async {
    final scenario = _selectedScenario;
    final uri =
        Uri.tryParse(_urlController.text.trim()) ??
        scenario.resolveUri(widget.baseUrl);
    final headers = _parseHeaders(_headersController.text);
    final bodyBytes = _buildBodyBytes(_method, _bodyController.text);
    await _runScenarioInternal(
      scenario: scenario,
      uri: uri,
      method: _method,
      headers: headers,
      bodyBytes: bodyBytes,
    );
  }

  Future<void> _runAll() async {
    if (_isRunningAll) {
      return;
    }
    setState(() {
      _isRunningAll = true;
    });
    try {
      for (var index = 0; index < kFunctionalScenarios.length; index += 1) {
        if (!mounted) {
          return;
        }
        final scenario = kFunctionalScenarios[index];
        final headers = <String, List<String>>{
          for (final entry in scenario.headers.entries)
            entry.key.toLowerCase(): <String>[entry.value],
        };
        final bodyBytes = scenario.body == null
            ? null
            : Uint8List.fromList(utf8.encode(scenario.body!));
        await _runScenarioInternal(
          scenario: scenario,
          uri: scenario.resolveUri(widget.baseUrl),
          method: scenario.method,
          headers: headers,
          bodyBytes: bodyBytes,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRunningAll = false;
        });
      }
    }
  }

  Future<void> _runScenarioInternal({
    required FunctionalScenario scenario,
    required Uri uri,
    required String method,
    required Map<String, List<String>> headers,
    Uint8List? bodyBytes,
  }) async {
    final previous =
        _snapshots[scenario.id] ?? const FunctionalScenarioSnapshot();
    setState(() {
      _snapshots[scenario.id] = previous.copyWith(isRunning: true);
    });

    final executor = widget.executeScenario ?? _runner.execute;
    var updated = previous.copyWith(isRunning: true);

    for (final engine in _activeEngines) {
      final result = await executor(
        engine: engine,
        scenario: scenario,
        uri: uri,
        method: method,
        headers: headers,
        bodyBytes: bodyBytes,
      );
      updated = switch (engine) {
        FunctionalEngine.dio => updated.copyWith(dio: result),
        FunctionalEngine.dioRust => updated.copyWith(dioRust: result),
        FunctionalEngine.nexaHttp => updated.copyWith(nexaHttp: result),
      };
      if (mounted) {
        setState(() {
          _snapshots[scenario.id] = updated;
        });
      }
    }

    if (mounted) {
      setState(() {
        _snapshots[scenario.id] = updated.copyWith(isRunning: false);
      });
    }
  }

  void _clearResults() {
    setState(() {
      _snapshots.clear();
    });
  }

  Map<String, List<String>> _parseHeaders(String raw) {
    final result = <String, List<String>>{};
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final idx = trimmed.indexOf(':');
      if (idx <= 0 || idx == trimmed.length - 1) {
        continue;
      }
      final name = trimmed.substring(0, idx).trim().toLowerCase();
      final value = trimmed.substring(idx + 1).trim();
      (result[name] ??= <String>[]).add(value);
    }
    return result;
  }

  Uint8List? _buildBodyBytes(String method, String rawBody) {
    if (method == 'GET' || method == 'HEAD') {
      return null;
    }
    if (rawBody.isEmpty) {
      return null;
    }
    return Uint8List.fromList(utf8.encode(rawBody));
  }

  ({int passed, int total}) _summaryCounts() {
    var passed = 0;
    var total = 0;
    for (final scenario in kFunctionalScenarios) {
      final snap = _snapshots[scenario.id];
      if (snap == null) {
        continue;
      }
      if (_engineMode == FunctionalEngineMode.compare) {
        if (snap.dio != null && snap.dioRust != null) {
          total += 1;
          if (snap.dio!.passed && snap.dioRust!.passed) {
            passed += 1;
          }
        }
      } else {
        final engine = _activeEngines.single;
        final result = snap.resultFor(engine);
        if (result != null) {
          total += 1;
          if (result.passed) {
            passed += 1;
          }
        }
      }
    }
    return (passed: passed, total: total);
  }

  @override
  Widget build(BuildContext context) {
    final counts = _summaryCounts();
    return Column(
      children: <Widget>[
        _buildToolbar(counts),
        const SizedBox(height: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 740) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SizedBox(width: 256, child: _buildScenarioList()),
                    const SizedBox(width: 12),
                    Expanded(child: _buildInspector()),
                  ],
                );
              }
              return ListView(
                children: <Widget>[
                  SizedBox(height: 240, child: _buildScenarioList()),
                  const SizedBox(height: 12),
                  SizedBox(height: 520, child: _buildInspector()),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar(({int passed, int total}) counts) {
    return DemoPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: CupertinoSlidingSegmentedControl<FunctionalEngineMode>(
                groupValue: _engineMode,
                children: <FunctionalEngineMode, Widget>{
                  for (final mode in FunctionalEngineMode.values)
                    mode: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Text(
                        mode.label,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                },
                onValueChanged: (value) {
                  if (value == null) {
                    return;
                  }
                  setState(() {
                    _engineMode = value;
                    if (value != FunctionalEngineMode.compare) {
                      _inspectedEngine = _activeEngines.single;
                    }
                  });
                },
              ),
            ),
          ),
          if (counts.total > 0) ...<Widget>[
            const SizedBox(width: 10),
            DemoPill(
              label: '${counts.passed}/${counts.total}',
              foreground: counts.passed == counts.total
                  ? DemoColors.pass
                  : DemoColors.warn,
              background: counts.passed == counts.total
                  ? DemoColors.passSoft
                  : DemoColors.warnSoft,
              fontSize: 12,
            ),
            const SizedBox(width: 6),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              onPressed: _isRunningAll ? null : _clearResults,
              child: const Text(
                'Clear',
                style: TextStyle(fontSize: 12.5, color: DemoColors.secondary),
              ),
            ),
          ],
          const SizedBox(width: 8),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            minimumSize: Size.zero,
            color: DemoColors.ink,
            borderRadius: BorderRadius.circular(8),
            onPressed: _isRunningAll ? null : _runAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_isRunningAll) ...<Widget>[
                  const CupertinoActivityIndicator(
                    radius: 6.5,
                    color: CupertinoColors.white,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  _isRunningAll ? 'Running' : 'Run All',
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
    );
  }

  Widget _buildScenarioList() {
    return DemoPanel(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ListView.separated(
        itemCount: kFunctionalScenarios.length,
        separatorBuilder: (_, _) => const SizedBox(
          height: 1,
          child: ColoredBox(color: DemoColors.subtleSurface),
        ),
        itemBuilder: (context, index) {
          final scenario = kFunctionalScenarios[index];
          final selected = index == _selectedIndex;
          final snapshot = _snapshots[scenario.id];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _selectScenario(index),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              color: selected ? DemoColors.accentSoft : null,
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 44,
                    child: DemoPill(
                      label: scenario.badge,
                      foreground: _badgeColor(scenario.badge),
                      background: _badgeColor(scenario.badge).withValues(
                        alpha: 0.10,
                      ),
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      scenario.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: DemoColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildRowStatus(snapshot),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRowStatus(FunctionalScenarioSnapshot? snapshot) {
    if (snapshot == null) {
      return const Text(
        '—',
        style: TextStyle(fontSize: 12, color: DemoColors.muted),
      );
    }
    if (snapshot.isRunning) {
      return const CupertinoActivityIndicator(radius: 6.5);
    }
    if (_engineMode == FunctionalEngineMode.compare) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _miniDotResult(snapshot.dio),
          const SizedBox(width: 6),
          _miniDotResult(snapshot.dioRust),
        ],
      );
    }
    final result = snapshot.resultFor(_activeEngines.single);
    if (result == null) {
      return const Text(
        '—',
        style: TextStyle(fontSize: 12, color: DemoColors.muted),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        DemoPill(
          label: result.shortOutcome,
          foreground: result.passed ? DemoColors.pass : DemoColors.fail,
          background: result.passed ? DemoColors.passSoft : DemoColors.failSoft,
        ),
        const SizedBox(width: 5),
        Text(
          '${result.elapsed.inMilliseconds}ms',
          style: const TextStyle(
            fontSize: 11.5,
            color: DemoColors.secondary,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }

  Widget _miniDotResult(FunctionalRunResult? result) {
    if (result == null) {
      return const Text(
        '·',
        style: TextStyle(fontSize: 12, color: DemoColors.muted),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: result.passed ? DemoColors.pass : DemoColors.fail,
          ),
        ),
        const SizedBox(width: 3),
        Text(
          '${result.elapsed.inMilliseconds}ms',
          style: const TextStyle(
            fontSize: 11,
            color: DemoColors.secondary,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }

  Widget _buildInspector() {
    final scenario = _selectedScenario;
    final snapshot = _snapshots[scenario.id];
    final isRunning = snapshot?.isRunning ?? false;
    final activeResult = _resolveInspectedResult(snapshot);

    return DemoPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildRequestBar(isRunning),
          if (_showRequestEditor) ...<Widget>[
            const SizedBox(height: 10),
            _buildRequestEditor(),
          ],
          const SizedBox(height: 12),
          _buildResultSummary(snapshot),
          const SizedBox(height: 12),
          Expanded(child: _buildResponseViewer(activeResult)),
        ],
      ),
    );
  }

  Widget _buildRequestBar(bool isRunning) {
    return Row(
      children: <Widget>[
        CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          minimumSize: Size.zero,
          color: DemoColors.subtleSurface,
          borderRadius: BorderRadius.circular(8),
          onPressed: () {
            final nextIndex = (_methods.indexOf(_method) + 1) % _methods.length;
            setState(() {
              _method = _methods[nextIndex];
            });
          },
          child: Text(
            _method,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _badgeColor(_method),
              fontFeatures: kTabularFigures,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: CupertinoTextField(
            controller: _urlController,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            style: const TextStyle(
              fontSize: 12.5,
              fontFamily: '.SF Mono',
              color: DemoColors.ink,
            ),
            decoration: BoxDecoration(
              color: DemoColors.subtleSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DemoColors.border),
            ),
            autocorrect: false,
            enableSuggestions: false,
          ),
        ),
        const SizedBox(width: 8),
        CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          minimumSize: Size.zero,
          color: _showRequestEditor
              ? DemoColors.accentSoft
              : DemoColors.subtleSurface,
          borderRadius: BorderRadius.circular(8),
          onPressed: () {
            setState(() {
              _showRequestEditor = !_showRequestEditor;
            });
          },
          child: Text(
            'Edit',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _showRequestEditor
                  ? DemoColors.accent
                  : DemoColors.secondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          minimumSize: Size.zero,
          color: DemoColors.accent,
          borderRadius: BorderRadius.circular(8),
          onPressed: isRunning || _isRunningAll ? null : _runSelected,
          child: Text(
            isRunning ? '...' : 'Run',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: CupertinoColors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRequestEditor() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Headers',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: DemoColors.secondary,
                ),
              ),
              const SizedBox(height: 4),
              CupertinoTextField(
                controller: _headersController,
                maxLines: 3,
                padding: const EdgeInsets.all(8),
                style: const TextStyle(fontSize: 12, fontFamily: '.SF Mono'),
                decoration: BoxDecoration(
                  color: DemoColors.subtleSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: DemoColors.border),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Body',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: DemoColors.secondary,
                ),
              ),
              const SizedBox(height: 4),
              CupertinoTextField(
                controller: _bodyController,
                maxLines: 3,
                padding: const EdgeInsets.all(8),
                style: const TextStyle(fontSize: 12, fontFamily: '.SF Mono'),
                decoration: BoxDecoration(
                  color: DemoColors.subtleSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: DemoColors.border),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResultSummary(FunctionalScenarioSnapshot? snapshot) {
    if (_engineMode == FunctionalEngineMode.compare) {
      final dioResult = snapshot?.dio;
      final rustResult = snapshot?.dioRust;
      final String? deltaLabel = _latencyDeltaLabel(dioResult, rustResult);
      return Row(
        children: <Widget>[
          Expanded(
            child: _EngineSummaryCard(
              title: 'Dio',
              result: dioResult,
              selected: _inspectedEngine == FunctionalEngine.dio,
              onTap: () => setState(() {
                _inspectedEngine = FunctionalEngine.dio;
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _EngineSummaryCard(
              title: 'Dio (Rust)',
              result: rustResult,
              deltaLabel: deltaLabel,
              selected: _inspectedEngine == FunctionalEngine.dioRust,
              onTap: () => setState(() {
                _inspectedEngine = FunctionalEngine.dioRust;
              }),
            ),
          ),
        ],
      );
    }

    final engine = _activeEngines.single;
    return _EngineSummaryCard(
      title: engine.label,
      result: snapshot?.resultFor(engine),
      selected: true,
      onTap: () {},
    );
  }

  FunctionalRunResult? _resolveInspectedResult(
    FunctionalScenarioSnapshot? snapshot,
  ) {
    if (snapshot == null) {
      return null;
    }
    if (_engineMode == FunctionalEngineMode.compare) {
      return snapshot.resultFor(_inspectedEngine) ??
          snapshot.dioRust ??
          snapshot.dio;
    }
    return snapshot.resultFor(_activeEngines.single);
  }

  Widget _buildResponseViewer(FunctionalRunResult? result) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DemoColors.codeBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: <Widget>[
                _ViewerTabButton(
                  label: 'Body',
                  active: !_showResponseHeaders,
                  onTap: () => setState(() => _showResponseHeaders = false),
                ),
                const SizedBox(width: 6),
                _ViewerTabButton(
                  label: 'Headers',
                  active: _showResponseHeaders,
                  onTap: () => setState(() => _showResponseHeaders = true),
                ),
                const Spacer(),
                if (result != null)
                  Text(
                    result.engine.label,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(
            height: 1,
            child: ColoredBox(color: Color(0xFF1E293B)),
          ),
          Expanded(
            child: result == null
                ? const Center(
                    child: Text(
                      '—',
                      style: TextStyle(
                        fontSize: 16,
                        color: Color(0xFF475569),
                      ),
                    ),
                  )
                : _buildResultContent(result),
          ),
        ],
      ),
    );
  }

  Widget _buildResultContent(FunctionalRunResult result) {
    if (_showResponseHeaders) {
      final text = result.headers.isEmpty
          ? '(none)'
          : result.headers.entries
                .map((e) => '${e.key}: ${e.value.join(', ')}')
                .join('\n');
      return _codeScroll(text);
    }

    if (result.errorKind != null) {
      return _codeScroll(
        '${result.errorKind}\n${result.errorMessage ?? ''}'.trim(),
      );
    }

    if (result.isPng && result.bodyBytes != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: ColoredBox(
                  color: CupertinoColors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Image.memory(
                      result.bodyBytes!,
                      width: 140,
                      height: 140,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'PNG · ${formatBytesCompact(result.byteLength)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF94A3B8),
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _codeScroll(_formatBodyText(result));
  }

  Widget _codeScroll(String text) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontFamily: '.SF Mono',
          color: DemoColors.codeFg,
          height: 1.45,
        ),
      ),
    );
  }

  String _formatBodyText(FunctionalRunResult result) {
    final bytes = result.bodyBytes;
    if (bytes == null || bytes.isEmpty) {
      return '(empty)';
    }
    final contentType = result.contentType?.toLowerCase() ?? '';
    final isBinary =
        contentType.contains('octet-stream') || contentType.startsWith('image/');
    if (isBinary) {
      final preview = bytes
          .take(48)
          .map((value) => value.toRadixString(16).padLeft(2, '0'))
          .join(' ');
      final suffix = bytes.length > 48 ? ' ...' : '';
      return '${formatBytesCompact(bytes.length)}\n$preview$suffix';
    }
    final raw = utf8.decode(
      bytes.length <= 4096 ? bytes : bytes.sublist(0, 4096),
      allowMalformed: true,
    );
    try {
      final decoded = jsonDecode(raw);
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return raw;
    }
  }

  String? _latencyDeltaLabel(
    FunctionalRunResult? baseline,
    FunctionalRunResult? candidate,
  ) {
    if (baseline == null || candidate == null) {
      return null;
    }
    final baseMs = baseline.elapsed.inMicroseconds;
    if (baseMs <= 0) {
      return null;
    }
    final delta = (candidate.elapsed.inMicroseconds - baseMs) / baseMs * 100;
    final prefix = delta > 0 ? '+' : '';
    return '$prefix${delta.toStringAsFixed(0)}%';
  }

  Color _badgeColor(String badge) => switch (badge) {
    'GET' || 'HEAD' || 'HDR' => DemoColors.accent,
    'POST' || 'PUT' || 'PTCH' => DemoColors.pass,
    'DEL' || '404' || '500' => DemoColors.fail,
    'TMO' || 'CNL' || '302' => DemoColors.warn,
    _ => const Color(0xFF7C3AED),
  };
}

class _EngineSummaryCard extends StatelessWidget {
  const _EngineSummaryCard({
    required this.title,
    required this.result,
    required this.selected,
    required this.onTap,
    this.deltaLabel,
  });

  final String title;
  final FunctionalRunResult? result;
  final bool selected;
  final VoidCallback onTap;
  final String? deltaLabel;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: DemoPanel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: selected ? DemoColors.accentSoft.withValues(alpha: 0.45) : DemoColors.surface,
        borderColor: selected ? DemoColors.accent : DemoColors.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: DemoColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (result != null)
                  DemoPill(
                    label: result!.passed
                        ? 'PASS · ${result!.shortOutcome}'
                        : 'FAIL · ${result!.shortOutcome}',
                    foreground: result!.passed
                        ? DemoColors.pass
                        : DemoColors.fail,
                    background: result!.passed
                        ? DemoColors.passSoft
                        : DemoColors.failSoft,
                  )
                else
                  const Text(
                    '—',
                    style: TextStyle(fontSize: 12, color: DemoColors.muted),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Text(
                  result == null
                      ? '— ms'
                      : '${result!.elapsed.inMilliseconds} ms',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: DemoColors.ink,
                    fontFeatures: kTabularFigures,
                  ),
                ),
                if (deltaLabel != null) ...<Widget>[
                  const SizedBox(width: 6),
                  DemoPill(
                    label: deltaLabel!,
                    foreground: deltaLabel!.startsWith('-')
                        ? DemoColors.pass
                        : DemoColors.secondary,
                    background: deltaLabel!.startsWith('-')
                        ? DemoColors.passSoft
                        : DemoColors.subtleSurface,
                  ),
                ],
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    result == null
                        ? '—'
                        : formatBytesCompact(result!.byteLength),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: DemoColors.secondary,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                ),
              ],
            ),
            if (result?.finalUrl != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                '→ ${Uri.tryParse(result!.finalUrl!)?.path ?? result!.finalUrl!}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: DemoColors.accent,
                  fontFamily: '.SF Mono',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ViewerTabButton extends StatelessWidget {
  const _ViewerTabButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active ? const Color(0xFF1E293B) : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: active ? CupertinoColors.white : const Color(0xFF94A3B8),
            ),
          ),
        ),
      ),
    );
  }
}
