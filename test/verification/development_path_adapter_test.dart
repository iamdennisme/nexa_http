import 'package:test/test.dart';

import '../../scripts/verification/command.dart';
import '../../scripts/verification/development_path_adapter.dart';
import '../../scripts/verification/model.dart';

void main() {
  test('Apple/Android development path runs macOS, iOS, and Android builds', () async {
    final commands = <VerificationCommand>[];
    final runner = createDevelopmentPathRunner(
      '/workspace',
      (command) async => commands.add(command),
    );

    await runner(const VerificationExecutionId('apple-android-macos'));

    expect(commands.map((command) => command.arguments), <List<String>>[
      <String>['clean'],
      <String>['pub', 'get'],
      <String>['test'],
      <String>['build', 'macos', '--debug'],
      <String>['build', 'ios', '--simulator', '--debug', '--no-codesign'],
      <String>['build', 'apk', '--debug', '--target-platform=android-arm64'],
    ]);
    for (final command in commands) {
      expect(command.environment, isEmpty);
    }
  });
}
