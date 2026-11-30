import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('root build hook delegates artifact preparation cleanly', () {
    final hook = File('hook/build.dart').readAsStringSync();
    expect(hook, contains('prepareNexaHttpNativeArtifact'));
    expect(hook, isNot(contains('Process.run')));
    expect(hook, isNot(contains('materializeNexaHttpNativeReleaseArtifact')));
  });

  test('macOS native build configures the Xcode SDK', () {
    final commonScript = File(
      'scripts/build_native_common.sh',
    ).readAsStringSync();
    final macosScript = File(
      'scripts/build_native_macos.sh',
    ).readAsStringSync();
    expect(commonScript, contains('configure_macos_sdk_env'));
    expect(commonScript, contains('xcrun --sdk macosx --show-sdk-path'));
    expect(commonScript, contains(r'-isysroot ${SDKROOT}'));
    expect(macosScript, contains('configure_macos_sdk_env'));
  });

  test('native build scripts bound rustup target installation', () {
    final commonScript = File(
      'scripts/build_native_common.sh',
    ).readAsStringSync();
    expect(commonScript, contains('rustup target list --installed'));
    expect(commonScript, contains('run_with_timeout 600 rustup target add'));
    expect(commonScript, contains('Command timed out after'));
  });
}
