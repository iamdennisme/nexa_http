import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nexa_http_demo/main.dart';
import 'package:nexa_http_demo/src/benchmark/benchmark_models.dart';

const String _screenshotDir = String.fromEnvironment(
  'SCREENSHOT_DIR',
  defaultValue: '',
);

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 90),
  String reason = 'Timed out waiting for condition',
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (condition()) {
      return;
    }
  }
  fail(reason);
}

Future<void> _saveScreenshot(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String fileName,
) async {
  if (_screenshotDir.isEmpty) {
    return;
  }
  await tester.pumpAndSettle(const Duration(milliseconds: 300));
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (byteData == null) {
    fail('Failed to encode screenshot $fileName');
  }
  final outDir = Directory(_screenshotDir);
  await outDir.create(recursive: true);
  final outFile = File('${outDir.path}/$fileName');
  await outFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
}

bool _hasTextContaining(String substring) {
  return find
      .byWidgetPredicate(
        (widget) =>
            widget is Text && (widget.data?.contains(substring) ?? false),
      )
      .evaluate()
      .isNotEmpty;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'macOS live demo exercises Functional (Compare) and Performance (Dio vs Dio Rust)',
    (WidgetTester tester) async {
      final captureKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: const NexaHttpDemoApp(
            initialBenchmarkConfig: BenchmarkConfig(
              baseUrl: 'https://httpbin.org',
              scenario: BenchmarkScenario.bytes,
              concurrency: 2,
              totalRequests: 6,
              payloadSize: 8192,
              warmupRequests: 1,
              timeoutMillis: 20000,
              pair: BenchmarkPair.dioVsDioRust,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Functional tab — Run All in Compare mode (Dio vs Dio Rust) across all 15 scenarios
      await tester.tap(find.text('Run All'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Run All').evaluate().isNotEmpty && _hasTextContaining('/15'),
        timeout: const Duration(seconds: 90),
        reason: 'Run All did not complete all 15 scenarios',
      );
      await _saveScreenshot(tester, captureKey, 'macos_v2_functional_all.png');

      // 2. Inspect PNG Image scenario (live rendered PNG + Dio vs Dio Rust timing)
      final scenarioScrollable = find.descendant(
        of: find.byType(ListView).first,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('PNG Image'),
        150,
        scrollable: scenarioScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('PNG Image'));
      await tester.pumpAndSettle();
      await _saveScreenshot(tester, captureKey, 'macos_v2_functional_png.png');

      // 3. Performance tab — Dio vs Dio (Rust)
      await tester.tap(find.text('Performance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Run Benchmark'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () =>
            _hasTextContaining('Latency (ms)') &&
            _hasTextContaining('Bytes Received'),
        timeout: const Duration(seconds: 90),
        reason: 'Performance benchmark did not finish',
      );
      await _saveScreenshot(tester, captureKey, 'macos_v2_performance.png');

      expect(find.text('Latency (ms)'), findsOneWidget);
      expect(find.text('Dio (Rust)'), findsWidgets);
    },
  );
}
