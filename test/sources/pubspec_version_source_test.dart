import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/sources/pubspec_version_source.dart';
import 'package:shipnotes/src/sources/version_source.dart';
import 'package:test/test.dart';

void main() {
  group('PubspecVersionSource', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_ver_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    Future<PubspecVersionSource> seedPubspec(String versionLine) async {
      final pubspecPath = p.join(tempDir.path, 'pubspec.yaml');
      final content = '''
name: test_app
description: A test app.
$versionLine
environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  http: ^1.0.0
''';
      await File(pubspecPath).writeAsString(content);
      return PubspecVersionSource(pubspecPath: pubspecPath);
    }

    test('patch bump increments patch and build', () async {
      final source = await seedPubspec('version: 1.2.3+45');
      final next = await source.bumpVersion(VersionBump.patch);
      expect(next, '1.2.4+46');
      expect(await source.currentVersion(), '1.2.4+46');
    });

    test('minor bump resets patch, increments build', () async {
      final source = await seedPubspec('version: 1.2.3+45');
      final next = await source.bumpVersion(VersionBump.minor);
      expect(next, '1.3.0+46');
    });

    test('major bump resets minor and patch, increments build', () async {
      final source = await seedPubspec('version: 1.2.3+45');
      final next = await source.bumpVersion(VersionBump.major);
      expect(next, '2.0.0+46');
    });

    test('version with no build number stays shapeless after bump', () async {
      final source = await seedPubspec('version: 1.2.3');
      final next = await source.bumpVersion(VersionBump.patch);
      expect(next, '1.2.4');
      expect(await source.currentVersion(), '1.2.4');
    });

    test('minor bump on a build-less version stays build-less', () async {
      final source = await seedPubspec('version: 1.2.3');
      final next = await source.bumpVersion(VersionBump.minor);
      expect(next, '1.3.0');
    });

    test(
      'writeVersion preserves surrounding content (comments, whitespace)',
      () async {
        final content = '''
name: test_app
# A comment above the version line
description: Fancy app
version: 1.0.0+1
# A comment below the version line

environment:
  sdk: '>=3.0.0 <4.0.0'
''';
        final pubspecPath = p.join(tempDir.path, 'pubspec.yaml');
        await File(pubspecPath).writeAsString(content);
        final source = PubspecVersionSource(pubspecPath: pubspecPath);
        await source.writeVersion('2.0.0+2');
        final after = await File(pubspecPath).readAsString();
        expect(after, contains('version: 2.0.0+2'));
        expect(after, contains('# A comment above the version line'));
        expect(after, contains('# A comment below the version line'));
        expect(after, contains('name: test_app'));
        expect(after, contains("sdk: '>=3.0.0 <4.0.0'"));
      },
    );
  });
}
