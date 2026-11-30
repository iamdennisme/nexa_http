import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';

import 'package:nexa_http/src/native/nexa_http_native_build_hook.dart';

Future<void> main(
  List<String> args, {
  NexaHttpNativeArtifactPreparer prepareArtifact =
      prepareNexaHttpNativeArtifact,
}) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) {
      return;
    }

    final codeConfig = input.config.code;
    final targetOS = _targetOS(codeConfig.targetOS);
    if (targetOS == null) {
      throw UnsupportedError(
        'Unsupported nexa_http target OS: ${codeConfig.targetOS}.',
      );
    }

    final targetArchitecture = _targetArchitecture(
      targetOS: targetOS,
      architecture: codeConfig.targetArchitecture,
    );
    final targetSdk = targetOS == 'ios'
        ? _iosTargetSdk(codeConfig.iOS.targetSdk)
        : null;

    final preparedFile = await prepareArtifact(
      packageRoot: Directory.fromUri(input.packageRoot).path,
      outputDirectory: Directory.fromUri(input.outputDirectory).path,
      targetOS: targetOS,
      targetArchitecture: targetArchitecture,
      targetSdk: targetSdk,
      candidateDirectory: input.userDefines
          .path(nexaHttpNativeCandidateDirectoryDefine)
          ?.toFilePath(),
      candidateRef:
          input.userDefines[nexaHttpNativeCandidateRefDefine] as String?,
    );

    output.assets.code.add(
      CodeAsset(
        package: input.packageName,
        name: nexaHttpNativeAssetName,
        linkMode: DynamicLoadingBundled(),
        file: preparedFile.uri,
      ),
    );
  });
}

String? _targetOS(OS os) {
  return switch (os) {
    OS.android => 'android',
    OS.iOS => 'ios',
    OS.macOS => 'macos',
    OS.windows => 'windows',
    OS.linux => 'linux',
    _ => null,
  };
}

String _targetArchitecture({
  required String targetOS,
  required Architecture architecture,
}) {
  return switch ((targetOS, architecture)) {
    ('android', Architecture.arm64) => 'arm64',
    ('ios', Architecture.arm64) => 'arm64',
    ('macos', Architecture.arm64) => 'arm64',
    ('windows', Architecture.x64) => 'x64',
    ('linux', Architecture.x64) => 'x64',
    _ => throw UnsupportedError(
      'Unsupported nexa_http target mapping: os=$targetOS architecture=$architecture.',
    ),
  };
}

String _iosTargetSdk(IOSSdk sdk) {
  return switch (sdk) {
    IOSSdk.iPhoneOS => 'iphoneos',
    IOSSdk.iPhoneSimulator => 'iphonesimulator',
    _ => throw UnsupportedError('Unsupported iOS target SDK: $sdk.'),
  };
}
