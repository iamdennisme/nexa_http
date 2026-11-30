import 'dart:convert';
import 'dart:io';

import 'package:nexa_http/src/native/nexa_http_native_build_hook.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../scripts/generate_native_asset_manifest.dart' as generate_manifest;

void main() {
  test('manifest generator script delegates to root native build hook helper', () {
    final script = File(
      'scripts/generate_native_asset_manifest.dart',
    ).readAsStringSync();

    expect(
      script,
      contains('package:nexa_http/src/native/nexa_http_native_build_hook.dart'),
    );
  });

  test(
    'manifest generator script emits manifest and SHA256SUMS for all 6 targets',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'nexa-http-generate-manifest-script-',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final distDir = Directory(p.join(tempDir.path, 'dist-native-assets'))
        ..createSync(recursive: true);
      for (final target in nexaHttpSupportedNativeTargets) {
        await File(
          p.join(distDir.path, target.releaseAssetFileName),
        ).writeAsString(target.releaseAssetFileName);
      }

      final manifestPath = p.join(
        tempDir.path,
        'out',
        'nexa_http_native_assets_manifest.json',
      );
      final shaPath = p.join(tempDir.path, 'out', 'SHA256SUMS');

      await generate_manifest.main(<String>[
        '--dist',
        distDir.path,
        '--output',
        manifestPath,
        '--sha-output',
        shaPath,
        '--base-url',
        'https://example.com/download/native',
      ]);

      final manifest =
          jsonDecode(await File(manifestPath).readAsString())
              as Map<String, Object?>;
      final assets = manifest['assets'] as List<Object?>;
      final shaLines = await File(shaPath).readAsLines();

      expect(manifest['package'], 'nexa_http');
      expect(manifest.containsKey('package_version'), isFalse);
      expect(assets, hasLength(6));
      expect(
        (assets.first as Map<String, Object?>)['source_url'],
        'https://example.com/download/native/nexa_http-native-android-arm64-v8a.so',
      );
      expect(shaLines, hasLength(6));
    },
  );
}
