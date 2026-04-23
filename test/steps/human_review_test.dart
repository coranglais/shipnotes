import 'dart:convert';
import 'dart:io';

import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/steps/human_review.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:test/test.dart';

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

ShipnotesConfig _config() => const ShipnotesConfig(
      app: AppConfig(name: 'T', description: 'T', audience: 'T'),
      versionSource: VersionSourceConfig(type: 'pubspec', path: 'pubspec.yaml'),
      commitSource: CommitSourceConfig(
        type: 'git',
        skipPrefixes: [],
        includeBody: false,
      ),
      output: OutputConfig(
        formatter: 'play_store',
        maxCharsPerLocale: 500,
        directory: 'release_notes/',
        filenamePattern: '{locale}.txt',
        locales: ['en'],
      ),
      llm: LlmConfig(
        provider: 'anthropic',
        model: 'claude-opus-4-7',
        maxTokens: 2000,
      ),
      pipeline: PipelineConfig(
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
  required bool skipConfirmation,
  List<String> filesWritten = const ['release_notes/v1.0.0/en.txt'],
}) =>
    StepContext(
      config: _config(),
      logger: Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      ),
      previousOutputs: {
        'generate_notes': {'files_written': filesWritten, 'locale_count': 1},
      },
      options: StepOptions(skipConfirmation: skipConfirmation),
      workingDirectory: '/tmp',
    );

void main() {
  group('HumanReviewStep', () {
    test('skip-confirmation bypasses prompt entirely', () async {
      var promptCalled = false;
      final step = HumanReviewStep(
        prompt: (_) async {
          promptCalled = true;
          return 'yes';
        },
        environment: const {}, // no EDITOR
      );
      final out = await step.run(_ctx(skipConfirmation: true));
      expect(promptCalled, isFalse);
      expect(out['skipped'], isTrue);
      expect(out['confirmed_at'], isA<String>());
    });

    test('"yes" confirmation proceeds and records confirmed_at', () async {
      final step = HumanReviewStep(
        prompt: (_) async => 'yes',
        environment: const {},
      );
      final out = await step.run(_ctx(skipConfirmation: false));
      expect(out['confirmed_at'], isA<String>());
      expect(out.containsKey('skipped'), isFalse);
    });

    test('"YES" (case-insensitive, trimmed) proceeds', () async {
      final step = HumanReviewStep(
        prompt: (_) async => '  YES  ',
        environment: const {},
      );
      final out = await step.run(_ctx(skipConfirmation: false));
      expect(out['confirmed_at'], isA<String>());
    });

    test('response other than "yes" aborts', () async {
      final step = HumanReviewStep(
        prompt: (_) async => 'no',
        environment: const {},
      );
      await expectLater(
        step.run(_ctx(skipConfirmation: false)),
        throwsA(isA<HumanReviewAborted>()),
      );
    });

    test('null stdin response (EOF) aborts', () async {
      final step = HumanReviewStep(
        prompt: (_) async => null,
        environment: const {},
      );
      await expectLater(
        step.run(_ctx(skipConfirmation: false)),
        throwsA(isA<HumanReviewAborted>()),
      );
    });

    test('EDITOR prompt runs editor on yes and still asks for confirm',
        () async {
      var editorCalled = false;
      String? editorPath;
      var questionsAsked = 0;
      final step = HumanReviewStep(
        prompt: (q) async {
          questionsAsked += 1;
          // First question is "Open in vim?" — accept default.
          // Second question is the final confirmation — answer "yes".
          return questionsAsked == 1 ? '' : 'yes';
        },
        editorRunner: (editor, path) async {
          editorCalled = true;
          editorPath = path;
        },
        environment: const {'EDITOR': 'vim'},
      );
      final out = await step.run(
        _ctx(
          skipConfirmation: false,
          filesWritten: const [
            'release_notes/v1.0.0/en.txt',
            'release_notes/v1.0.0/fr.txt',
          ],
        ),
      );
      expect(editorCalled, isTrue);
      expect(editorPath, endsWith('en.txt'));
      expect(out['confirmed_at'], isA<String>());
    });
  });
}
