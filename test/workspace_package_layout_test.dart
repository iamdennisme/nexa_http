import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('workspace uses root nexa_http plus optional nexa_http_dio only', () {
    final rootPubspec =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    expect(rootPubspec['name'], 'nexa_http');

    final packagesDir = Directory(p.join(Directory.current.path, 'packages'));
    final packageNames = packagesDir
        .listSync()
        .whereType<Directory>()
        .map((dir) => File(p.join(dir.path, 'pubspec.yaml')))
        .where((file) => file.existsSync())
        .map((file) => (loadYaml(file.readAsStringSync()) as YamlMap)['name'])
        .whereType<String>()
        .toSet();

    expect(packageNames, const <String>{'nexa_http_dio'});
  });
}
