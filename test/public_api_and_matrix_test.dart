import 'dart:io';

import 'package:nexa_http/src/native/nexa_http_native_build_hook.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('target matrix covers exactly the 5 platforms / 6 supported targets', () {
    final keys = nexaHttpSupportedNativeTargets
        .map(
          (t) =>
              '${t.targetOS}:${t.targetArchitecture}:${t.targetSdk ?? 'none'}',
        )
        .toList();

    expect(keys, const <String>[
      'android:arm64:none',
      'ios:arm64:iphoneos',
      'ios:arm64:iphonesimulator',
      'macos:arm64:none',
      'windows:x64:none',
      'linux:x64:none',
    ]);
    for (final target in nexaHttpSupportedNativeTargets) {
      expect(target.nativeAssetId, nexaHttpNativeAssetId);
    }
  });

  test('public root barrel exports only the minimal 4 API symbols', () {
    final barrel = File(p.join(Directory.current.path, 'lib', 'nexa_http.dart'))
        .readAsStringSync();
    expect(barrel, contains('NexaHttpClient'));
    expect(barrel, contains('NexaHttpResponse'));
    expect(barrel, contains('ResponseBody'));
    expect(barrel, contains('NexaHttpException'));
    expect(barrel, contains('NexaHttpFailureKind'));
    expect(barrel, isNot(contains('NativeTransport')));
    expect(barrel, isNot(contains('NexaHttpBindings')));
    expect(barrel, isNot(contains('RequestBuilder')));
    expect(barrel, isNot(contains('NexaHttpClientBuilder')));
  });

  test('root pubspec stays zero-Dio, zero-freezed, and pure Dart Native Assets', () {
    final pubspec = File(p.join(Directory.current.path, 'pubspec.yaml'))
        .readAsStringSync();
    expect(pubspec, contains('name: nexa_http'));
    expect(pubspec, isNot(contains('dio:')));
    expect(pubspec, isNot(contains('freezed')));
    expect(pubspec, isNot(contains('json_serializable')));
    expect(pubspec, isNot(contains('ffiPlugin:')));
  });
}
