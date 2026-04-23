import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/steps/build.dart';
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

ShipnotesConfig _config({
  String buildCommand = 'echo built',
  String buildOutput = 'out.aab',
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
        requireCleanGit: true,
        requireMainBranch: true,
        runDartAnalyze: true,
        runDartFormatCheck: true,
        runTests: true,
        runArbConsistencyCheck: true,
        arbDirectory: null,
        arbTemplate: null,
        buildCommand: buildCommand,
        buildOutput: buildOutput,
        upload: const UploadConfig(enabled: false),
      ),
    );

StepContext _ctx({
  required ShipnotesConfig config,
  required String workingDirectory,
  bool dryRun = false,
}) =>
    StepContext(
      config: config,
      logger: Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      ),
      previousOutputs: const {
        'version_bump': {'previous_version': '1.0.0', 'new_version': '1.0.1'},
      },
      options: StepOptions(dryRun: dryRun),
      workingDirectory: workingDirectory,
    );

void main() {
  group('BuildStep', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_build_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test(
      'successful build records artifact path and size on disk',
      () async {
        final artifactPath = p.join(tempDir.path, 'out.aab');
        final step = BuildStep(
          runProcess: (exe, args, {workingDirectory}) async {
            // Fake: create the expected artifact on "build".
            await File(artifactPath).writeAsString('binary bytes');
            return ProcessResult(0, 0, 'Built ok', '');
          },
        );
        final out = await step.run(
          _ctx(config: _config(), workingDirectory: tempDir.path),
        );
        expect(out['artifact_path'], artifactPath);
        expect(out['artifact_size_bytes'], 'binary bytes'.length);
        expect(out['dry_run'], false);
      },
    );

    test('missing artifact after successful exit throws', () async {
      final step = BuildStep(
        runProcess: (exe, args, {workingDirectory}) async =>
            ProcessResult(0, 0, '', ''),
      );
      await expectLater(
        step.run(_ctx(config: _config(), workingDirectory: tempDir.path)),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('artifact not found'),
          ),
        ),
      );
    });

    test('non-zero exit code throws with stdout/stderr', () async {
      final step = BuildStep(
        runProcess: (exe, args, {workingDirectory}) async =>
            ProcessResult(0, 1, 'compile output', 'compile errors'),
      );
      await expectLater(
        step.run(_ctx(config: _config(), workingDirectory: tempDir.path)),
        throwsA(
          isA<StateError>()
              .having((e) => e.message, 'message', contains('compile errors'))
              .having((e) => e.message, 'message', contains('exit 1')),
        ),
      );
    });

    test('dry-run skips subprocess and reports placeholder size', () async {
      var called = false;
      final step = BuildStep(
        runProcess: (exe, args, {workingDirectory}) async {
          called = true;
          return ProcessResult(0, 0, '', '');
        },
      );
      final out = await step.run(
        _ctx(
          config: _config(),
          workingDirectory: tempDir.path,
          dryRun: true,
        ),
      );
      expect(called, isFalse);
      expect(out['dry_run'], true);
      expect(out['artifact_size_bytes'], 0);
    });
  });
}
