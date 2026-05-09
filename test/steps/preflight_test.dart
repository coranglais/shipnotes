import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/steps/preflight.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:shipnotes/src/util/run_process.dart' show ProcessRunner;
import 'package:test/test.dart';

/// Minimal [IOSink] that drops everything — silences Logger in tests.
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

/// Builds a canned [ProcessRunner]: map keyed by `"<cmd> <args joined>"`.
ProcessRunner cannedRunner(Map<String, ProcessResult> canned) {
  return (String exe, List<String> args, {String? workingDirectory}) async {
    final key = '$exe ${args.join(" ")}';
    final result = canned[key];
    if (result == null) {
      throw StateError('Unexpected subprocess: $key');
    }
    return result;
  };
}

ProcessResult ok([String stdout = '']) => ProcessResult(0, 0, stdout, '');

ProcessResult fail(int code, {String stdout = '', String stderr = ''}) =>
    ProcessResult(0, code, stdout, stderr);

/// A subprocess runner where every call the step might make succeeds
/// cleanly (clean git tree, main branch, analyze/format/test pass).
ProcessRunner allPassing() => cannedRunner({
      'git status --porcelain': ok(''),
      'git rev-parse --abbrev-ref HEAD': ok('main\n'),
      'dart analyze': ok(''),
      'dart format --set-exit-if-changed .': ok(''),
      'dart test': ok(''),
    });

ShipnotesConfig _config({
  bool requireCleanGit = true,
  bool requireMainBranch = true,
  bool runDartAnalyze = true,
  bool runDartFormatCheck = true,
  bool runTests = true,
  bool runArbConsistencyCheck = false,
  String? arbDirectory,
  String? arbTemplate,
}) =>
    ShipnotesConfig(
      app: const AppConfig(name: 'T', description: 'T', audience: 'T'),
      versionSource: const VersionSourceConfig(
        type: 'pubspec',
        path: 'pubspec.yaml',
      ),
      commitSource: const CommitSourceConfig(
        type: 'git',
        skipPrefixes: [],
        includeBody: false,
      ),
      output: const OutputConfig(
        formatter: 'play_store',
        maxCharsPerLocale: 500,
        directory: 'release_notes/',
        filenamePattern: '{locale}.txt',
        locales: ['en'],
      ),
      llm: const LlmConfig(
        provider: 'anthropic',
        model: 'claude-opus-4-7',
        maxTokens: 2000,
      ),
      pipeline: PipelineConfig(
        requireCleanGit: requireCleanGit,
        requireMainBranch: requireMainBranch,
        runDartAnalyze: runDartAnalyze,
        runDartFormatCheck: runDartFormatCheck,
        runTests: runTests,
        runArbConsistencyCheck: runArbConsistencyCheck,
        arbDirectory: arbDirectory,
        arbTemplate: arbTemplate,
        buildCommand: 'echo',
        buildOutput: 'out',
        upload: const UploadConfig(enabled: false),
      ),
    );

StepContext _ctx({
  required ShipnotesConfig config,
  required String workingDirectory,
  bool skipConfirmation = true,
}) =>
    StepContext(
      config: config,
      logger: Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      ),
      previousOutputs: const {},
      options: StepOptions(skipConfirmation: skipConfirmation),
      workingDirectory: workingDirectory,
    );

Future<Directory> _makeTempRepo() async {
  final dir = await Directory.systemTemp.createTemp('shipnotes_pre_');
  // Seed a .gitignore that already has .shipnotes/ so the soft check
  // is a no-op in most tests.
  await File(
    p.join(dir.path, '.gitignore'),
  ).writeAsString('.shipnotes/\n');
  return dir;
}

void main() {
  group('PreflightStep', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await _makeTempRepo();
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('clean repo with all checks passing succeeds', () async {
      final step = PreflightStep(
        runProcess: allPassing(),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
      );
      final ctx = _ctx(config: _config(), workingDirectory: tempDir.path);
      final out = await step.run(ctx);
      expect(out, isEmpty);
    });

    test('dirty working tree fails', () async {
      final step = PreflightStep(
        runProcess: cannedRunner({
          'git status --porcelain': ok(' M foo.txt\n'),
          'git rev-parse --abbrev-ref HEAD': ok('main\n'),
          'dart analyze': ok(),
          'dart format --set-exit-if-changed .': ok(),
          'dart test': ok(),
        }),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
      );
      final ctx = _ctx(config: _config(), workingDirectory: tempDir.path);
      await expectLater(
        step.run(ctx),
        throwsA(
          isA<PreflightException>().having(
            (e) => e.message,
            'message',
            contains('git clean'),
          ),
        ),
      );
    });

    test('wrong branch fails', () async {
      final step = PreflightStep(
        runProcess: cannedRunner({
          'git status --porcelain': ok(),
          'git rev-parse --abbrev-ref HEAD': ok('feature-xyz\n'),
          'dart analyze': ok(),
          'dart format --set-exit-if-changed .': ok(),
          'dart test': ok(),
        }),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
      );
      final ctx = _ctx(config: _config(), workingDirectory: tempDir.path);
      await expectLater(
        step.run(ctx),
        throwsA(
          isA<PreflightException>().having(
            (e) => e.message,
            'message',
            contains('branch is main/master'),
          ),
        ),
      );
    });

    test('dart analyze failure fails preflight', () async {
      final step = PreflightStep(
        runProcess: cannedRunner({
          'git status --porcelain': ok(),
          'git rev-parse --abbrev-ref HEAD': ok('main\n'),
          'dart analyze': fail(1, stdout: 'error: Undefined name "x".'),
          'dart format --set-exit-if-changed .': ok(),
          'dart test': ok(),
        }),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
      );
      final ctx = _ctx(config: _config(), workingDirectory: tempDir.path);
      await expectLater(
        step.run(ctx),
        throwsA(
          isA<PreflightException>().having(
            (e) => e.message,
            'message',
            contains('dart analyze'),
          ),
        ),
      );
    });

    test('missing SHIPNOTES_ANTHROPIC_KEY fails', () async {
      final step = PreflightStep(
        runProcess: allPassing(),
        environment: const {},
      );
      final ctx = _ctx(config: _config(), workingDirectory: tempDir.path);
      await expectLater(
        step.run(ctx),
        throwsA(
          isA<PreflightException>().having(
            (e) => e.message,
            'message',
            contains('SHIPNOTES_ANTHROPIC_KEY'),
          ),
        ),
      );
    });

    test('ARB mismatch fails with clear message', () async {
      // Template has keys {hello, goodbye}; Spanish has only {hello}.
      final arbDir = Directory(p.join(tempDir.path, 'l10n'));
      await arbDir.create();
      await File(p.join(arbDir.path, 'app_en.arb')).writeAsString(
        jsonEncode({
          'hello': 'Hello {name}',
          'goodbye': 'Goodbye',
          '@hello': {
            'placeholders': {
              'name': {'type': 'String'},
            },
          },
        }),
      );
      await File(p.join(arbDir.path, 'app_es.arb')).writeAsString(
        jsonEncode({'hello': 'Hola {name}'}),
      );

      final step = PreflightStep(
        runProcess: allPassing(),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
      );
      final ctx = _ctx(
        config: _config(
          runArbConsistencyCheck: true,
          arbDirectory: 'l10n',
          arbTemplate: 'app_en.arb',
        ),
        workingDirectory: tempDir.path,
      );
      await expectLater(
        step.run(ctx),
        throwsA(
          isA<PreflightException>().having(
            (e) => e.message,
            'message',
            contains('ARB consistency'),
          ),
        ),
      );
    });

    test('.gitignore prompt adds .shipnotes/ entry on yes', () async {
      // Remove the .shipnotes/ line seeded by _makeTempRepo.
      final gitignore = File(p.join(tempDir.path, '.gitignore'));
      await gitignore.writeAsString('# existing rules\nbuild/\n');
      final step = PreflightStep(
        runProcess: allPassing(),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
        gitignorePrompt: (_) async => true,
      );
      final ctx = _ctx(
        config: _config(),
        workingDirectory: tempDir.path,
        skipConfirmation: false,
      );
      await step.run(ctx);
      final content = await gitignore.readAsString();
      expect(content, contains('.shipnotes/'));
      expect(content, contains('# existing rules'));
    });

    test(
      '.gitignore prompt declined logs warning and does not fail preflight',
      () async {
        final gitignore = File(p.join(tempDir.path, '.gitignore'));
        await gitignore.writeAsString('build/\n');
        final step = PreflightStep(
          runProcess: allPassing(),
          environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
          gitignorePrompt: (_) async => false,
        );
        final ctx = _ctx(
          config: _config(),
          workingDirectory: tempDir.path,
          skipConfirmation: false,
        );
        await step.run(ctx);
        final content = await gitignore.readAsString();
        expect(content, isNot(contains('.shipnotes/')));
      },
    );

    test('--skip-confirmation bypasses the gitignore prompt entirely',
        () async {
      final gitignore = File(p.join(tempDir.path, '.gitignore'));
      await gitignore.writeAsString('build/\n');
      var promptCalled = false;
      final step = PreflightStep(
        runProcess: allPassing(),
        environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'x'},
        gitignorePrompt: (_) async {
          promptCalled = true;
          return true;
        },
      );
      final ctx = _ctx(
        config: _config(),
        workingDirectory: tempDir.path,
        skipConfirmation: true,
      );
      await step.run(ctx);
      expect(promptCalled, isFalse);
      final content = await gitignore.readAsString();
      expect(content, isNot(contains('.shipnotes/')));
    });
  });
}
