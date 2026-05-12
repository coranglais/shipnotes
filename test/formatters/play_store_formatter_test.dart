import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/formatters/play_store_formatter.dart';
import 'package:test/test.dart';

OutputConfig makeConfig({
  String directory = 'release_notes/v{version}/',
  String filenamePattern = '{locale}.txt',
  List<String> locales = const ['en', 'es'],
}) {
  return OutputConfig(
    formatter: 'play_store',
    directory: directory,
    filenamePattern: filenamePattern,
    locales: locales,
  );
}

void main() {
  group('PlayStoreFormatter', () {
    late Directory tempDir;
    late PlayStoreFormatter formatter;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_fmt_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      formatter = PlayStoreFormatter(baseDirectory: tempDir.path);
    });

    test('writes one file per locale with expected content', () async {
      final files = await formatter.write(
        localeToNotes: {'en': 'English notes.', 'es': 'Notas en espanol.'},
        version: '1.2.3',
        config: makeConfig(),
      );
      expect(files.length, 2);
      final enFile = File(
        p.join(tempDir.path, 'release_notes', 'v1.2.3', 'en.txt'),
      );
      final esFile = File(
        p.join(tempDir.path, 'release_notes', 'v1.2.3', 'es.txt'),
      );
      expect(await enFile.readAsString(), 'English notes.');
      expect(await esFile.readAsString(), 'Notas en espanol.');
    });

    test(
      'interpolates {version} in directory and {locale} in filename',
      () async {
        final files = await formatter.write(
          localeToNotes: {'en': 'Hi'},
          version: '2.0.0-rc.1',
          config: makeConfig(
            directory: 'notes/{version}/',
            filenamePattern: 'release-{locale}.md',
          ),
        );
        expect(files.length, 1);
        final expected = File(
          p.join(tempDir.path, 'notes', '2.0.0-rc.1', 'release-en.md'),
        );
        expect(expected.existsSync(), isTrue);
        expect(await expected.readAsString(), 'Hi');
      },
    );

    test(
      'over-limit locale throws with locale name and length diagnostic',
      () async {
        final longNotes = 'x' * 501;
        await expectLater(
          formatter.write(
            localeToNotes: {'en': longNotes},
            version: '1.0.0',
            config: makeConfig(),
          ),
          throwsA(
            isA<OutputFormatterException>()
                .having((e) => e.message, 'message', contains('en'))
                .having((e) => e.message, 'message', contains('501'))
                .having((e) => e.message, 'message', contains('500')),
          ),
        );
        // No files should have been written.
        final dir = Directory(p.join(tempDir.path, 'release_notes'));
        expect(dir.existsSync(), isFalse);
      },
    );

    test('declares maxCharsPerLocale == 500 (Google Play policy)', () {
      expect(PlayStoreFormatter().maxCharsPerLocale, 500);
    });

    test('returns the list of files written', () async {
      final files = await formatter.write(
        localeToNotes: {'en': 'a', 'fr': 'b', 'ca': 'c'},
        version: '1.0.0',
        config: makeConfig(locales: const ['en', 'fr', 'ca']),
      );
      expect(files.map((f) => p.basename(f.path)).toSet(), {
        'en.txt',
        'fr.txt',
        'ca.txt',
      });
      for (final f in files) {
        expect(f.existsSync(), isTrue);
      }
    });

    test('creates the target directory tree if it does not exist', () async {
      final targetDir = Directory(
        p.join(tempDir.path, 'deep', 'nested', 'path', 'v1.0.0'),
      );
      expect(targetDir.existsSync(), isFalse);
      await formatter.write(
        localeToNotes: {'en': 'Hi'},
        version: '1.0.0',
        config: makeConfig(directory: 'deep/nested/path/v{version}/'),
      );
      expect(targetDir.existsSync(), isTrue);
    });
  });
}
