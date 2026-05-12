import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/formatters/play_store_formatter.dart';
import 'package:shipnotes/src/llm/llm_provider.dart';
import 'package:shipnotes/src/llm/prompt_template.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/steps/generate_notes.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:test/test.dart';

/// PlayStoreFormatter override that declares a different
/// `maxCharsPerLocale`. Used to assert that GenerateNotesStep sources
/// the limit from the formatter (not from config or hardcoded).
class _BiggerLimitFormatter extends PlayStoreFormatter {
  _BiggerLimitFormatter({super.baseDirectory});

  @override
  int get maxCharsPerLocale => 750;
}

class _MockLLMProvider implements LLMProvider {
  final List<String> _responses;
  final List<String> capturedPrompts = [];
  int? capturedMaxTokens;
  String? capturedModel;

  _MockLLMProvider(String response) : _responses = [response];

  /// Returns successive responses on successive `complete` calls.
  /// Falls back to the last response if the list runs out — useful
  /// for defensive testing of "retried more times than I told it to."
  _MockLLMProvider.sequenced(List<String> responses)
      : _responses = List.from(responses);

  String? get capturedPrompt =>
      capturedPrompts.isEmpty ? null : capturedPrompts.last;

  int get callCount => capturedPrompts.length;

  @override
  Future<String> complete({
    required String prompt,
    required int maxTokens,
    String? model,
  }) async {
    capturedPrompts.add(prompt);
    capturedMaxTokens = maxTokens;
    capturedModel = model;
    final idx = capturedPrompts.length - 1;
    return _responses[idx < _responses.length ? idx : _responses.length - 1];
  }
}

class _NullSink implements IOSink {
  @override
  Encoding encoding = utf8;
  @override
  void write(Object? _) {}
  @override
  void writeln([Object? _ = '']) {}
  @override
  void writeAll(Iterable<dynamic> _, [String __ = '']) {}
  @override
  void writeCharCode(int _) {}
  @override
  void add(List<int> _) {}
  @override
  void addError(Object _, [StackTrace? __]) {}
  @override
  Future<void> addStream(Stream<List<int>> _) async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> flush() async {}
  @override
  Future<void> get done => Future.value();
}

ShipnotesConfig _config({List<String> locales = const ['en', 'fr']}) =>
    ShipnotesConfig(
      app: const AppConfig(
        name: 'Cuando',
        description: 'A tracking app',
        audience: 'end users',
      ),
      versionSource: const VersionSourceConfig(
        type: 'pubspec',
        path: 'pubspec.yaml',
      ),
      commitSource: const CommitSourceConfig(
        type: 'git',
        skipPrefixes: [],
        includeBody: false,
      ),
      output: OutputConfig(
        formatter: 'play_store',
        directory: 'release_notes/v{version}/',
        filenamePattern: '{locale}.txt',
        locales: locales,
      ),
      llm: const LlmConfig(
        provider: 'anthropic',
        model: 'claude-opus-4-7',
        maxTokens: 2000,
      ),
      pipeline: const PipelineConfig(
        requireCleanGit: true,
        requireMainBranch: true,
        runDartAnalyze: true,
        runDartFormatCheck: true,
        runTests: true,
        runArbConsistencyCheck: true,
        arbDirectory: null,
        arbTemplate: null,
        buildCommand: 'echo',
        buildOutput: 'out',
        upload: UploadConfig(enabled: false),
      ),
    );

StepContext _ctx({
  required ShipnotesConfig config,
  required String workingDirectory,
  required List<Map<String, dynamic>> commits,
  String previousVersion = '1.0.0+1',
  String newVersion = '1.0.1+2',
}) =>
    StepContext(
      config: config,
      logger: Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      ),
      previousOutputs: {
        'version_bump': {
          'previous_version': previousVersion,
          'new_version': newVersion,
        },
        'collect_commits': {'commits': commits, 'count': commits.length},
      },
      options: const StepOptions(),
      workingDirectory: workingDirectory,
    );

void main() {
  group('GenerateNotesStep', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_gen_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('interpolates all expected values into the prompt', () async {
      final mock = _MockLLMProvider(
        jsonEncode({'en': 'Hello', 'fr': 'Bonjour'}),
      );
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          'App={{app_name}}; Desc={{app_description}}; Aud={{app_audience}}; '
          'Prev={{previous_version}}; New={{new_version}}; '
          'Max={{max_chars}}; Locales={{locales_human}}; '
          'Json={{locales_json}}; Commits={{commit_list}}',
        ),
      );
      await step.run(
        _ctx(
          config: _config(locales: const ['en', 'fr']),
          workingDirectory: tempDir.path,
          commits: const [
            {'sha': 'a', 'subject': 'add feature X', 'type': 'feat'},
            {'sha': 'b', 'subject': 'untyped commit', 'type': null},
          ],
        ),
      );
      final sent = mock.capturedPrompt!;
      expect(sent, contains('App=Cuando'));
      expect(sent, contains('Desc=A tracking app'));
      expect(sent, contains('Aud=end users'));
      expect(sent, contains('Prev=1.0.0+1'));
      expect(sent, contains('New=1.0.1+2'));
      expect(sent, contains('Max=500'));
      expect(sent, contains('Locales=English, French'));
      expect(sent, contains('Json=["en","fr"]'));
      expect(sent, contains('- feat: add feature X'));
      expect(sent, contains('- untyped commit'));
      expect(mock.capturedModel, 'claude-opus-4-7');
      expect(mock.capturedMaxTokens, 2000);
    });

    test('max_chars comes from the formatter, not from config', () async {
      // The injected formatter overrides maxCharsPerLocale to 750. If
      // GenerateNotesStep sources the limit correctly from the
      // formatter, the rendered prompt should contain "Max=750"
      // regardless of any global config value.
      final mock = _MockLLMProvider(
        jsonEncode({'en': 'short', 'fr': 'court'}),
      );
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: _BiggerLimitFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          'Max={{max_chars}}; {{app_name}} {{new_version}} '
          '{{previous_version}} {{app_description}} {{app_audience}} '
          '{{locales_human}} {{locales_json}} {{commit_list}}',
        ),
      );
      await step.run(
        _ctx(
          config: _config(locales: const ['en', 'fr']),
          workingDirectory: tempDir.path,
          commits: const [
            {'sha': 'a', 'subject': 's', 'type': 'feat'},
          ],
        ),
      );
      final sent = mock.capturedPrompt!;
      expect(sent, contains('Max=750'));
      expect(sent, isNot(contains('Max=500')));
    });

    test('successful JSON response writes one file per locale', () async {
      final mock = _MockLLMProvider(
        jsonEncode({'en': 'English notes.', 'fr': 'Notes françaises.'}),
      );
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          '{{app_name}} {{new_version}} {{previous_version}} {{max_chars}} '
          '{{app_description}} {{app_audience}} {{locales_human}} '
          '{{locales_json}} {{commit_list}}',
        ),
      );
      final out = await step.run(
        _ctx(
          config: _config(locales: const ['en', 'fr']),
          workingDirectory: tempDir.path,
          commits: const [
            {'sha': 'a', 'subject': 's', 'type': 'feat'},
          ],
        ),
      );
      expect(out['locale_count'], 2);
      expect(
        File(
          p.join(tempDir.path, 'release_notes', 'v1.0.1+2', 'en.txt'),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          p.join(tempDir.path, 'release_notes', 'v1.0.1+2', 'fr.txt'),
        ).existsSync(),
        isTrue,
      );
    });

    test('malformed JSON response throws with raw body in message', () async {
      final rawBody = 'this is definitely not json';
      final mock = _MockLLMProvider(rawBody);
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          '{{app_name}} {{new_version}} {{previous_version}} {{max_chars}} '
          '{{app_description}} {{app_audience}} {{locales_human}} '
          '{{locales_json}} {{commit_list}}',
        ),
      );
      await expectLater(
        step.run(
          _ctx(
            config: _config(),
            workingDirectory: tempDir.path,
            commits: const [],
          ),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains(rawBody),
          ),
        ),
      );
    });

    test('markdown fences are stripped before JSON parsing', () async {
      final mock = _MockLLMProvider(
        '```json\n${jsonEncode({'en': 'Fenced'})}\n```',
      );
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          '{{app_name}} {{new_version}} {{previous_version}} {{max_chars}} '
          '{{app_description}} {{app_audience}} {{locales_human}} '
          '{{locales_json}} {{commit_list}}',
        ),
      );
      final out = await step.run(
        _ctx(
          config: _config(locales: const ['en']),
          workingDirectory: tempDir.path,
          commits: const [],
        ),
      );
      expect(out['locale_count'], 1);
      final file = File(
        p.join(tempDir.path, 'release_notes', 'v1.0.1+2', 'en.txt'),
      );
      expect(await file.readAsString(), 'Fenced');
    });

    test('files_written output contains written paths', () async {
      final mock = _MockLLMProvider(jsonEncode({'en': 'hi'}));
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          '{{app_name}} {{new_version}} {{previous_version}} {{max_chars}} '
          '{{app_description}} {{app_audience}} {{locales_human}} '
          '{{locales_json}} {{commit_list}}',
        ),
      );
      final out = await step.run(
        _ctx(
          config: _config(locales: const ['en']),
          workingDirectory: tempDir.path,
          commits: const [],
        ),
      );
      final files = (out['files_written'] as List).cast<String>();
      expect(files.length, 1);
      expect(files.single, endsWith('en.txt'));
    });

    test('unknown locale code throws with add-to-map guidance', () async {
      final mock = _MockLLMProvider('{}');
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate('{{locales_human}}'),
      );
      await expectLater(
        step.run(
          _ctx(
            config: _config(locales: const ['xx']),
            workingDirectory: tempDir.path,
            commits: const [],
          ),
        ),
        throwsA(
          isA<StateError>()
              .having((e) => e.message, 'message', contains('xx'))
              .having((e) => e.message, 'message', contains('localeNames')),
        ),
      );
    });

    test(
      'first attempt within budget: no retry, no over_limit_locales',
      () async {
        final mock = _MockLLMProvider(
          jsonEncode({'en': 'short', 'fr': 'court'}),
        );
        final step = GenerateNotesStep(
          llmProvider: mock,
          outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
          promptTemplate: PromptTemplate(
            '{{app_name}} {{new_version}} {{previous_version}} '
            '{{max_chars}} {{target_chars}} {{app_description}} '
            '{{app_audience}} {{locales_human}} {{locales_json}} '
            '{{commit_list}}',
          ),
        );
        final out = await step.run(
          _ctx(
            config: _config(locales: const ['en', 'fr']),
            workingDirectory: tempDir.path,
            commits: const [
              {'sha': 'a', 'subject': 's', 'type': 'feat'},
            ],
          ),
        );
        expect(mock.callCount, 1);
        expect(out['over_limit_locales'], isEmpty);
        expect(out['max_chars_per_locale'], 500);
      },
    );

    test(
      'one-locale-over-limit retry converges on the second attempt',
      () async {
        // First attempt: fr is 501 chars (over by 1). en is fine.
        // Retry: returns a shortened fr that fits.
        final initial = jsonEncode({'en': 'OK', 'fr': 'x' * 501});
        final retry = jsonEncode({'fr': 'court'});
        final mock = _MockLLMProvider.sequenced([initial, retry]);
        final step = GenerateNotesStep(
          llmProvider: mock,
          outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
          promptTemplate: PromptTemplate(
            '{{app_name}} {{new_version}} {{previous_version}} '
            '{{max_chars}} {{target_chars}} {{app_description}} '
            '{{app_audience}} {{locales_human}} {{locales_json}} '
            '{{commit_list}}',
          ),
        );
        final out = await step.run(
          _ctx(
            config: _config(locales: const ['en', 'fr']),
            workingDirectory: tempDir.path,
            commits: const [
              {'sha': 'a', 'subject': 's', 'type': 'feat'},
            ],
          ),
        );
        expect(mock.callCount, 2);
        // Retry prompt names the over-limit locale and the limit.
        expect(mock.capturedPrompts[1], contains('fr'));
        expect(mock.capturedPrompts[1], contains('501'));
        expect(mock.capturedPrompts[1], contains('500'));
        // After convergence, no locales remain over-limit.
        expect(out['over_limit_locales'], isEmpty);
        // The written fr.txt is the shortened version.
        final frFile = File(
          p.join(tempDir.path, 'release_notes', 'v1.0.1+2', 'fr.txt'),
        );
        expect(await frFile.readAsString(), 'court');
      },
    );

    test(
      'all 3 attempts fail: soft fall-through writes files and reports '
      'over_limit_locales',
      () async {
        // Every attempt stays over-limit for fr. Three attempts total
        // (1 initial + 2 retries). Step should not throw; files
        // should be written; over_limit_locales should be populated.
        final stillTooLong = jsonEncode({'fr': 'x' * 600});
        final mock = _MockLLMProvider.sequenced([
          jsonEncode({'en': 'OK', 'fr': 'y' * 700}),
          stillTooLong,
          stillTooLong,
        ]);
        final step = GenerateNotesStep(
          llmProvider: mock,
          outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
          promptTemplate: PromptTemplate(
            '{{app_name}} {{new_version}} {{previous_version}} '
            '{{max_chars}} {{target_chars}} {{app_description}} '
            '{{app_audience}} {{locales_human}} {{locales_json}} '
            '{{commit_list}}',
          ),
        );
        final out = await step.run(
          _ctx(
            config: _config(locales: const ['en', 'fr']),
            workingDirectory: tempDir.path,
            commits: const [
              {'sha': 'a', 'subject': 's', 'type': 'feat'},
            ],
          ),
        );
        // 1 initial + 2 retries = 3 total.
        expect(mock.callCount, 3);
        final overLimit = (out['over_limit_locales'] as List).cast<Map>();
        expect(overLimit.length, 1);
        expect(overLimit.single['locale'], 'fr');
        expect(overLimit.single['actual'], 600);
        expect(overLimit.single['max'], 500);
        // Files were written despite the over-limit content (soft mode).
        final frFile = File(
          p.join(tempDir.path, 'release_notes', 'v1.0.1+2', 'fr.txt'),
        );
        expect(frFile.existsSync(), isTrue);
        expect((await frFile.readAsString()).length, 600);
      },
    );

    test('target_chars placeholder is rendered alongside max_chars', () async {
      final mock = _MockLLMProvider(jsonEncode({'en': 'short'}));
      final step = GenerateNotesStep(
        llmProvider: mock,
        outputFormatter: PlayStoreFormatter(baseDirectory: tempDir.path),
        promptTemplate: PromptTemplate(
          'Target={{target_chars}} Max={{max_chars}} '
          '{{app_name}} {{new_version}} {{previous_version}} '
          '{{app_description}} {{app_audience}} {{locales_human}} '
          '{{locales_json}} {{commit_list}}',
        ),
      );
      await step.run(
        _ctx(
          config: _config(locales: const ['en']),
          workingDirectory: tempDir.path,
          commits: const [],
        ),
      );
      // Default target = (500 * 0.85).round() = 425.
      expect(mock.capturedPrompt, contains('Target=425'));
      expect(mock.capturedPrompt, contains('Max=500'));
    });
  });
}
