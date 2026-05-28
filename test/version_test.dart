import 'dart:io';

import 'package:shipnotes/src/version.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('readShipnotesVersion', () {
    test('returns the version declared in pubspec.yaml', () async {
      // Read pubspec.yaml directly from the test working dir to derive
      // the expected version, then call the helper under test and
      // compare. Detects drift if pubspec is bumped without updating
      // anything the runtime path reads.
      final pubspecContent = await File('pubspec.yaml').readAsString();
      final yaml = loadYaml(pubspecContent) as Map;
      final expected = yaml['version'].toString();

      final actual = await readShipnotesVersion();
      expect(actual, expected);
      expect(actual, isNot('unknown'));
    });
  });
}
