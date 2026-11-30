import 'dart:io';

import 'package:path/path.dart' as p;

import 'command.dart';
import 'external_consumer_adapter.dart';
import 'model.dart';

typedef ReleasedConsumerRunner =
    Future<void> Function(VerificationExecutionId executionId);

ReleasedConsumerRunner createReleasedConsumerRunner({
  required String repoUrl,
  required String ref,
  required Uri fixtureUrl,
  required Map<String, String> deviceIds,
  required VerificationCommandRunner runCommand,
  required ExternalRuntimeProofMarkerTracker runtimeProofTracker,
}) {
  return (executionId) async {
    final tempRoot = await Directory.systemTemp.createTemp(
      'nexa_http_released_consumer_',
    );
    final runtimeSmoke = createFlutterRuntimeSmokeRunner(
      runCommand,
      deviceIdForTargetOS: (targetOS) => deviceIds[targetOS] ?? '',
      proofTracker: runtimeProofTracker,
    );
    try {
      for (final platform in externalConsumerPlatformsForExecution(
        executionId,
      )) {
        final fixtureDirectory = Directory(
          p.join(tempRoot.path, platform.targetOS),
        );
        await fixtureDirectory.create(recursive: true);
        await runCommand(
          VerificationCommand(
            executable: 'flutter',
            arguments: platform.createArguments,
            workingDirectory: fixtureDirectory.path,
          ),
        );
        await configureExternalConsumerFixture(
          fixtureDirectory,
          targetOS: platform.targetOS,
        );
        await File(p.join(fixtureDirectory.path, 'pubspec.yaml')).writeAsString(
          buildReleasedConsumerPubspec(
            repoUrl: repoUrl,
            ref: ref,
            targetOS: platform.targetOS,
          ),
        );
        final libDirectory = Directory(p.join(fixtureDirectory.path, 'lib'));
        await libDirectory.create(recursive: true);
        await File(
          p.join(libDirectory.path, 'main.dart'),
        ).writeAsString(buildExternalConsumerRuntimeMain());
        await runCommand(
          VerificationCommand(
            executable: 'flutter',
            arguments: const <String>['pub', 'get'],
            workingDirectory: fixtureDirectory.path,
          ),
        );
        await runCommand(
          VerificationCommand(
            executable: 'flutter',
            arguments: externalConsumerBuildArguments(
              platform: platform,
              fixtureUrl: fixtureUrl,
            ),
            workingDirectory: fixtureDirectory.path,
          ),
        );
        await runtimeSmoke(
          fixtureDirectory: fixtureDirectory,
          platform: platform,
          fixtureUrl: fixtureUrl,
          environment: const <String, String>{},
        );
      }
    } finally {
      if (tempRoot.existsSync()) {
        await tempRoot.delete(recursive: true);
      }
    }
  };
}

String buildReleasedConsumerPubspec({
  required String repoUrl,
  required String ref,
  required String targetOS,
}) {
  final resolvedRepoUrl = repoUrl.trim();
  final resolvedRef = ref.trim();
  if (resolvedRepoUrl.isEmpty) {
    throw StateError('Released consumer repository URL is required');
  }
  if (resolvedRef.isEmpty || resolvedRef == 'vX.Y.Z') {
    throw StateError('Released consumer requires a real git ref');
  }
  const supportedPlatforms = <String>{
    'android',
    'ios',
    'macos',
    'windows',
    'linux',
  };
  if (!supportedPlatforms.contains(targetOS)) {
    throw StateError('Unsupported released consumer platform: $targetOS');
  }
  return '''
name: nexa_http_released_consumer_fixture
publish_to: none

environment:
  sdk: ^3.11.0

dependencies:
  flutter:
    sdk: flutter
  nexa_http:
    git:
      url: $resolvedRepoUrl
      ref: $resolvedRef
''';
}
