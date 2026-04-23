import 'dart:convert';
import 'dart:io';

import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:shipnotes/src/steps/upload.dart';
import 'package:test/test.dart';

/// Captures each writeln into a list for test assertions.
class _CaptureSink implements IOSink {
  final List<String> lines = [];

  @override
  Encoding encoding = utf8;
  @override
  void write(Object? obj) {
    lines.add(obj?.toString() ?? '');
  }

  @override
  void writeln([Object? obj = '']) {
    lines.add(obj?.toString() ?? '');
  }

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

ShipnotesConfig _config({required bool uploadEnabled}) => ShipnotesConfig(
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
        buildCommand: 'echo',
        buildOutput: 'out',
        upload: UploadConfig(enabled: uploadEnabled),
      ),
    );

void main() {
  group('UploadStep', () {
    test('disabled upload logs the disabled message and manual hint', () async {
      final stdoutSink = _CaptureSink();
      final stderrSink = _CaptureSink();
      final logger = Logger(sink: stdoutSink, errorSink: stderrSink);
      final ctx = StepContext(
        config: _config(uploadEnabled: false),
        logger: logger,
        previousOutputs: const {
          'build': {'artifact_path': '/tmp/app.aab'},
        },
        options: const StepOptions(),
        workingDirectory: '/tmp',
      );
      final out = await UploadStep().run(ctx);
      expect(out['uploaded'], false);
      expect(out['manual_action_required'], true);
      final stdoutText = stdoutSink.lines.join('\n');
      expect(stdoutText, contains('Upload disabled'));
      expect(stdoutText, contains('/tmp/app.aab'));
    });

    test(
      'enabled-but-stubbed logs the not-yet-implemented warning',
      () async {
        final stdoutSink = _CaptureSink();
        final stderrSink = _CaptureSink();
        final logger = Logger(sink: stdoutSink, errorSink: stderrSink);
        final ctx = StepContext(
          config: _config(uploadEnabled: true),
          logger: logger,
          previousOutputs: const {
            'build': {'artifact_path': '/tmp/app.aab'},
          },
          options: const StepOptions(),
          workingDirectory: '/tmp',
        );
        final out = await UploadStep().run(ctx);
        expect(out['uploaded'], false);
        expect(out['manual_action_required'], true);
        // The not-yet-implemented message goes to stderr via warn().
        final stderrText = stderrSink.lines.join('\n');
        expect(stderrText, contains('not yet implemented'));
        expect(stderrText, contains('developers.google.com/android-publisher'));
      },
    );
  });
}
