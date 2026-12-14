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
      final content =
          '''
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

    test('nextVersion patch computes correctly without writing', () async {
      final pubspecPath = p.join(tempDir.path, 'pubspec.yaml');
      final source = await seedPubspec('version: 1.2.3+45');
      final before = await File(pubspecPath).readAsString();
      final next = await source.nextVersion(VersionBump.patch);
      expect(next, '1.2.4+46');
      expect(
        await File(pubspecPath).readAsString(),
        before,
        reason:
            'nextVersion must not write — that is the whole point of '
            'the compute/write split',
      );
      expect(
        await source.currentVersion(),
        '1.2.3+45',
        reason: 'pubspec on disk still reports the unchanged version',
      );
    });

    test('nextVersion minor resets patch, increments build', () async {
      final source = await seedPubspec('version: 1.2.3+45');
      final next = await source.nextVersion(VersionBump.minor);
      expect(next, '1.3.0+46');
    });

    test(
      'nextVersion major resets minor and patch, increments build',
      () async {
        final source = await seedPubspec('version: 1.2.3+45');
        final next = await source.nextVersion(VersionBump.major);
        expect(next, '2.0.0+46');
      },
    );

    test('nextVersion on a build-less version stays build-less', () async {
      final source = await seedPubspec('version: 1.2.3');
      final next = await source.nextVersion(VersionBump.patch);
      expect(next, '1.2.4');
    });

    test('nextVersion + writeVersion together produce the expected on-disk '
        'state', () async {
      final pubspecPath = p.join(tempDir.path, 'pubspec.yaml');
      final source = await seedPubspec('version: 1.2.3+45');
      final next = await source.nextVersion(VersionBump.patch);
      await source.writeVersion(next);
      expect(await source.currentVersion(), '1.2.4+46');
      expect(
        await File(pubspecPath).readAsString(),
        contains('version: 1.2.4+46'),
      );
    });

    test(
      'deprecated bumpVersion still composes nextVersion + writeVersion',
      () async {
        final pubspecPath = p.join(tempDir.path, 'pubspec.yaml');
        final source = await seedPubspec('version: 1.2.3+45');
        // ignore: deprecated_member_use_from_same_package
        final next = await source.bumpVersion(VersionBump.patch);
        expect(next, '1.2.4+46');
        expect(
          await File(pubspecPath).readAsString(),
          contains('version: 1.2.4+46'),
        );
      },
    );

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
