import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('root Native Assets hook delegates artifact preparation cleanly', () {
    final rootPubspec = File('pubspec.yaml').readAsStringSync();
    expect(rootPubspec, contains('name: nexa_http'));
    expect(rootPubspec, contains('code_assets: ^1.0.0'));
    expect(rootPubspec, contains('hooks: ^1.0.2'));

    final hook = File('hook/build.dart').readAsStringSync();
    expect(hook, contains('prepareNexaHttpNativeArtifact'));
    expect(hook, isNot(contains('Process.run')));
    expect(hook, isNot(contains('DynamicLibrary')));
  });

  test('official demo depends only on root nexa_http with zero carriers', () {
    final pubspec = File(
      p.join('app', 'demo', 'pubspec.yaml'),
    ).readAsStringSync();
    expect(pubspec, contains('nexa_http:'));
    expect(pubspec, contains('path: ../..'));
    expect(pubspec, isNot(contains('nexa_http_native_')));
  });
}
