import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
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

/// Buffering [IOSink] that captures writes so tests can inspect log
/// output (used to assert that the over-limit warning was emitted).
class _BufferSink implements IOSink {
  final StringBuffer _buffer = StringBuffer();

  String get output => _buffer.toString();

  @override
  Encoding encoding = utf8;
  @override
  void write(Object? obj) => _buffer.write(obj);
  @override
  void writeln([Object? obj = '']) => _buffer.writeln(obj);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) {
    var first = true;
    for (final o in objects) {
      if (!first) _buffer.write(separator);
      _buffer.write(o);
      first = false;
    }
  }

  @override
  void writeCharCode(int charCode) => _buffer.writeCharCode(charCode);
  @override
  void add(List<int> data) => _buffer.write(utf8.decode(data));
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {}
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
  List<Map<String, Object>> overLimitLocales = const [],
  int? maxCharsPerLocale,
  bool allowOverLimit = false,
  Logger? logger,
}) =>
    StepContext(
      config: _config(),
      logger: logger ??
          Logger(
            level: LogLevel.error,
            sink: _NullSink(),
            errorSink: _NullSink(),
          ),
      previousOutputs: {
        'generate_notes': {
          'files_written': filesWritten,
          'locale_count': filesWritten.length,
          if (maxCharsPerLocale != null)
            'max_chars_per_locale': maxCharsPerLocale,
          'over_limit_locales': overLimitLocales,
        },
      },
      options: StepOptions(
        skipConfirmation: skipConfirmation,
        allowOverLimit: allowOverLimit,
      ),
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

    test(
      'over_limit_locales surfaced as warning before the editor prompt',
      () async {
        // Build a temp dir + file that's within budget on disk so the
        // post-confirmation re-check passes. The warning fires off
        // generate_notes' reported state, independent of the
        // on-disk content.
        final tempDir = await Directory.systemTemp.createTemp(
          'shipnotes_review_warn_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });
        final frFile = File(p.join(tempDir.path, 'fr.txt'));
        await frFile.writeAsString('short');

        final sink = _BufferSink();
        final inspectableLogger = Logger(
          level: LogLevel.info,
          sink: sink,
          errorSink: sink,
        );
        final step = HumanReviewStep(
          prompt: (_) async => 'yes',
          environment: const {},
        );
        await step.run(
          _ctx(
            skipConfirmation: false,
            filesWritten: [frFile.path],
            overLimitLocales: const [
              {'locale': 'fr', 'actual': 612, 'max': 500},
              {'locale': 'ca', 'actual': 528, 'max': 500},
            ],
            maxCharsPerLocale: 500,
            logger: inspectableLogger,
          ),
        );
        expect(sink.output, contains('Locales over length limit'));
        expect(sink.output, contains('fr (612/500)'));
        expect(sink.output, contains('ca (528/500)'));
        expect(sink.output, contains('Edit before continuing'));
      },
    );

    test(
      'aborts after confirmation if a locale on disk is still over limit',
      () async {
        // Generate-notes reported the locale as over-limit; the user
        // did not edit it (file on disk is still > 500). After "yes",
        // HumanReviewStep must reject the release.
        final tempDir = await Directory.systemTemp.createTemp(
          'shipnotes_review_recheck_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });
        final frFile = File(p.join(tempDir.path, 'fr.txt'));
        await frFile.writeAsString('y' * 600);

        final step = HumanReviewStep(
          prompt: (_) async => 'yes',
          environment: const {},
        );
        await expectLater(
          step.run(
            _ctx(
              skipConfirmation: false,
              filesWritten: [frFile.path],
              overLimitLocales: const [
                {'locale': 'fr', 'actual': 600, 'max': 500},
              ],
              maxCharsPerLocale: 500,
            ),
          ),
          throwsA(
            isA<HumanReviewAborted>()
                .having((e) => e.message, 'message', contains('500'))
                .having(
                  (e) => e.message,
                  'message',
                  contains('--allow-over-limit'),
                ),
          ),
        );
      },
    );

    test(
      '--allow-over-limit bypasses the post-confirmation length check',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'shipnotes_review_allow_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });
        final frFile = File(p.join(tempDir.path, 'fr.txt'));
        await frFile.writeAsString('y' * 600);

        final step = HumanReviewStep(
          prompt: (_) async => 'yes',
          environment: const {},
        );
        final out = await step.run(
          _ctx(
            skipConfirmation: false,
            filesWritten: [frFile.path],
            overLimitLocales: const [
              {'locale': 'fr', 'actual': 600, 'max': 500},
            ],
            maxCharsPerLocale: 500,
            allowOverLimit: true,
          ),
        );
        expect(out['confirmed_at'], isA<String>());
      },
    );

    test(
      'user edits to within budget pass the post-confirmation check',
      () async {
        // generate-notes reported the locale as over-limit; the user
        // edited the file via $EDITOR to bring it within budget. The
        // post-confirmation check re-reads from disk and accepts.
        final tempDir = await Directory.systemTemp.createTemp(
          'shipnotes_review_edited_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });
        final frFile = File(p.join(tempDir.path, 'fr.txt'));
        await frFile.writeAsString('shortened to fit');

        final step = HumanReviewStep(
          prompt: (_) async => 'yes',
          environment: const {},
        );
        final out = await step.run(
          _ctx(
            skipConfirmation: false,
            filesWritten: [frFile.path],
            overLimitLocales: const [
              {'locale': 'fr', 'actual': 612, 'max': 500},
            ],
            maxCharsPerLocale: 500,
          ),
        );
        expect(out['confirmed_at'], isA<String>());
      },
    );

    test(
      '--skip-confirmation still enforces length budget against on-disk '
      'files',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'shipnotes_review_skip_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });
        final frFile = File(p.join(tempDir.path, 'fr.txt'));
        await frFile.writeAsString('y' * 600);

        final step = HumanReviewStep(
          prompt: (_) async => 'should-not-be-called',
          environment: const {},
        );
        await expectLater(
          step.run(
            _ctx(
              skipConfirmation: true,
              filesWritten: [frFile.path],
              overLimitLocales: const [
                {'locale': 'fr', 'actual': 600, 'max': 500},
              ],
              maxCharsPerLocale: 500,
            ),
          ),
          throwsA(isA<HumanReviewAborted>()),
        );
      },
    );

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
