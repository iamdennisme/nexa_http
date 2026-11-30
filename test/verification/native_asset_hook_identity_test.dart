import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('no legacy carrier packages, local fixture servers, or manual loaders exist', () {
    for (final removedDir in const <String>[
      'fixture_server',
      'packages/nexa_http',
      'packages/nexa_http_native_internal',
      'packages/nexa_http_native_android',
      'packages/nexa_http_native_ios',
      'packages/nexa_http_native_macos',
      'packages/nexa_http_native_windows',
    ]) {
      expect(Directory(removedDir).existsSync(), isFalse, reason: removedDir);
    }

    for (final script in const <String>[
      'scripts/build_native_android.sh',
      'scripts/build_native_ios.sh',
      'scripts/build_native_macos.sh',
      'scripts/build_native_windows.sh',
      'scripts/build_native_linux.sh',
    ]) {
      final source = File(script).readAsStringSync();
      expect(source, isNot(contains('DynamicLibrary.open')), reason: script);
      expect(source, isNot(contains('packages/nexa_http_native_')), reason: script);
    }
  });
}
