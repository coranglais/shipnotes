import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/config.dart';
import 'package:test/test.dart';

void main() {
  group('ShipnotesConfig.load', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_cfg_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    Future<String> writeConfig(String yaml) async {
      final file = File(p.join(tempDir.path, 'shipnotes.yaml'));
      await file.writeAsString(yaml);
      return file.path;
    }

    test('valid config loads with all fields populated', () async {
      final configPath = await writeConfig('''
app:
  name: TestApp
  description: A test app
  audience: developers

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git
  skip_prefixes: [chore, test]
  include_body: true

output:
  formatter: play_store
  directory: notes/
  filename_pattern: "{locale}.md"
  locales: [en, fr]

llm:
  provider: anthropic
  model: claude-foo-1
  max_tokens: 1500

pipeline:
  require_clean_git: false
  require_main_branch: false
  run_dart_analyze: false
  run_dart_format_check: false
  run_tests: false
  run_arb_consistency_check: false
  arb_directory: lib/l10n/
  arb_template: app_en.arb
  build_command: flutter build apk
  build_output: build/app/outputs/flutter-apk/app-release.apk
  upload:
    enabled: true
''');

      final config = await ShipnotesConfig.load(configPath);
      expect(config.app.name, 'TestApp');
      expect(config.app.description, 'A test app');
      expect(config.app.audience, 'developers');
      expect(config.versionSource.type, 'pubspec');
      expect(config.versionSource.path, 'pubspec.yaml');
      expect(config.commitSource.type, 'git');
      expect(config.commitSource.skipPrefixes, ['chore', 'test']);
      expect(config.commitSource.includeBody, true);
      expect(config.output.formatter, 'play_store');
      expect(config.output.directory, 'notes/');
      expect(config.output.filenamePattern, '{locale}.md');
      expect(config.output.locales, ['en', 'fr']);
      expect(config.llm.provider, 'anthropic');
      expect(config.llm.model, 'claude-foo-1');
      expect(config.llm.maxTokens, 1500);
      expect(config.pipeline.requireCleanGit, false);
      expect(config.pipeline.requireMainBranch, false);
      expect(config.pipeline.runDartAnalyze, false);
      expect(config.pipeline.runDartFormatCheck, false);
      expect(config.pipeline.runTests, false);
      expect(config.pipeline.runArbConsistencyCheck, false);
      expect(config.pipeline.arbDirectory, 'lib/l10n/');
      expect(config.pipeline.arbTemplate, 'app_en.arb');
      expect(config.pipeline.buildCommand, 'flutter build apk');
      expect(
        config.pipeline.buildOutput,
        'build/app/outputs/flutter-apk/app-release.apk',
      );
      expect(config.pipeline.upload.enabled, true);
    });

    test('minimal config loads with defaults applied', () async {
      final configPath = await writeConfig('''
app:
  name: Minimal
  description: Just the required fields
  audience: anyone

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
''');

      final config = await ShipnotesConfig.load(configPath);
      expect(config.commitSource.skipPrefixes, isEmpty);
      expect(config.commitSource.includeBody, false);
      expect(config.output.filenamePattern, '{locale}.txt');
      expect(config.llm.model, 'claude-opus-4-7');
      expect(config.llm.maxTokens, 2000);
      expect(config.pipeline.requireCleanGit, true);
      expect(config.pipeline.requireMainBranch, true);
      expect(config.pipeline.runDartAnalyze, true);
      expect(config.pipeline.runDartFormatCheck, true);
      expect(config.pipeline.runTests, true);
      expect(config.pipeline.runArbConsistencyCheck, true);
      expect(config.pipeline.arbDirectory, isNull);
      expect(config.pipeline.arbTemplate, isNull);
      expect(config.pipeline.upload.enabled, false);
    });

    test('required field missing throws with clear message', () async {
      final configPath = await writeConfig('''
app:
  name: MissingFields
  description: No audience below

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
''');

      await expectLater(
        ShipnotesConfig.load(configPath),
        throwsA(
          isA<ConfigException>()
              .having((e) => e.message, 'message', contains('audience'))
              .having((e) => e.path, 'path', 'app'),
        ),
      );
    });

    test('unknown top-level key throws', () async {
      final configPath = await writeConfig('''
app:
  name: A
  description: B
  audience: C

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab

bogus_section:
  what: huh
''');

      await expectLater(
        ShipnotesConfig.load(configPath),
        throwsA(
          isA<ConfigException>().having(
            (e) => e.message,
            'message',
            contains('bogus_section'),
          ),
        ),
      );
    });

    test('unknown nested key throws (app.foo)', () async {
      final configPath = await writeConfig('''
app:
  name: A
  description: B
  audience: C
  foo: bar

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
''');

      await expectLater(
        ShipnotesConfig.load(configPath),
        throwsA(
          isA<ConfigException>()
              .having((e) => e.message, 'message', contains('foo'))
              .having((e) => e.path, 'path', 'app'),
        ),
      );
    });

    test(
      'invalid formatter throws with message listing valid options',
      () async {
        final configPath = await writeConfig('''
app:
  name: A
  description: B
  audience: C

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: bogus_formatter
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
''');

        await expectLater(
          ShipnotesConfig.load(configPath),
          throwsA(
            isA<ConfigException>()
                .having(
                  (e) => e.message,
                  'message',
                  contains('bogus_formatter'),
                )
                .having((e) => e.message, 'message', contains('play_store')),
          ),
        );
      },
    );

    test(
      'old config with output.max_chars_per_locale throws migration error',
      () async {
        final configPath = await writeConfig('''
app:
  name: A
  description: B
  audience: C

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  max_chars_per_locale: 500
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
''');

        await expectLater(
          ShipnotesConfig.load(configPath),
          throwsA(
            isA<ConfigException>()
                .having(
                  (e) => e.message,
                  'message',
                  contains('max_chars_per_locale'),
                )
                .having(
                  (e) => e.message,
                  'message',
                  contains('OutputFormatter'),
                )
                .having((e) => e.path, 'path', 'output'),
          ),
        );
      },
    );

    test(
      'unknown locale code throws at load time with supported-list hint',
      () async {
        final configPath = await writeConfig('''
app:
  name: A
  description: B
  audience: C

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  directory: release_notes/
  locales: [en, de, ja]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
''');

        await expectLater(
          ShipnotesConfig.load(configPath),
          throwsA(
            isA<ConfigException>()
                .having((e) => e.message, 'message', contains('de'))
                .having((e) => e.message, 'message', contains('ja'))
                .having((e) => e.message, 'message', contains('Supported'))
                .having((e) => e.message, 'message', contains('localeNames'))
                .having((e) => e.path, 'path', 'output'),
          ),
        );
      },
    );

    test(
      'arb_directory without arb_template throws at load time',
      () async {
        final configPath = await writeConfig('''
app:
  name: A
  description: B
  audience: C

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git

output:
  formatter: play_store
  directory: release_notes/
  locales: [en]

llm:
  provider: anthropic

pipeline:
  build_command: echo build
  build_output: out.aab
  arb_directory: lib/l10n/
''');

        await expectLater(
          ShipnotesConfig.load(configPath),
          throwsA(
            isA<ConfigException>()
                .having(
                  (e) => e.message,
                  'message',
                  contains('arb_template'),
                )
                .having(
                  (e) => e.message,
                  'message',
                  contains('arb_directory'),
                )
                .having((e) => e.path, 'path', 'pipeline'),
          ),
        );
      },
    );

    test('example/shipnotes.yaml loads successfully (smoke test)', () async {
      final examplePath = p.join(
        Directory.current.path,
        'example',
        'shipnotes.yaml',
      );
      final config = await ShipnotesConfig.load(examplePath);
      expect(config.app.name, 'Cuando');
      expect(config.output.formatter, 'play_store');
      expect(config.output.locales, ['en', 'es', 'fr', 'ca', 'ru', 'cs']);
      expect(config.pipeline.upload.enabled, false);
      expect(config.pipeline.arbDirectory, 'lib/l10n/');
      expect(config.pipeline.arbTemplate, 'app_en.arb');
    });
  });
}
