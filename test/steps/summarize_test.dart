import 'dart:convert';
import 'dart:io';

import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:shipnotes/src/steps/summarize.dart';
import 'package:test/test.dart';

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

void main() {
  group('SummarizeStep', () {
    test('full pipeline outputs produce a summary with every field', () async {
      final sink = _CaptureSink();
      final logger = Logger(sink: sink, errorSink: _CaptureSink());
      final ctx = StepContext(
        config: _config(),
        logger: logger,
        previousOutputs: const {
          'version_bump': {
            'previous_version': '1.0.0+1',
            'new_version': '1.0.1+2',
          },
          'commit_and_tag': {
            'tag': 'v1.0.1+2',
            'commit_sha': 'abc123',
            'dry_run': false,
          },
          'build': {
            'artifact_path': '/tmp/out.aab',
            'artifact_size_bytes': 1024,
          },
          'generate_notes': {
            'files_written': [
              '/tmp/release_notes/v1.0.1+2/en.txt',
              '/tmp/release_notes/v1.0.1+2/fr.txt',
            ],
            'locale_count': 2,
          },
          'upload': {'uploaded': false, 'manual_action_required': true},
        },
        options: const StepOptions(),
        workingDirectory: '/tmp',
      );
      await SummarizeStep().run(ctx);
      final text = sink.lines.join('\n');
      expect(text, contains('Release summary'));
      expect(text, contains('1.0.1+2'));
      expect(text, contains('from 1.0.0+1'));
      expect(text, contains('v1.0.1+2'));
      expect(text, contains('abc123'));
      expect(text, contains('/tmp/out.aab'));
      expect(text, contains('1024 bytes'));
      expect(text, contains('en.txt'));
      expect(text, contains('fr.txt'));
      expect(text, contains('Manual action required'));
    });

    test('dry-run: no Release summary, no phantom Tag/Artifact lines',
        () async {
      // Under --dry-run, CommitAndTagStep and BuildStep populate `tag`
      // and `artifact_path` in their outputs even though no tag or
      // artifact was actually created. If SummarizeStep used those
      // fields it would print a misleading "Release summary" box right
      // before the dry-run closing summary in bin/shipnotes.dart.
      // Assert the step is a no-op under dry-run.
      final sink = _CaptureSink();
      final logger = Logger(sink: sink, errorSink: _CaptureSink());
      final ctx = StepContext(
        config: _config(),
        logger: logger,
        previousOutputs: const {
          'version_bump': {
            'previous_version': '1.0.0+1',
            'new_version': '1.0.1+2',
          },
          'commit_and_tag': {
            'tag': 'v1.0.1+2',
            'commit_sha': null,
            'dry_run': true,
          },
          'build': {
            'artifact_path': '/tmp/out.aab',
            'artifact_size_bytes': 0,
            'dry_run': true,
          },
          'generate_notes': {
            'files_written': ['/tmp/.shipnotes/dry-run/en.txt'],
            'locale_count': 1,
          },
          'upload': {'uploaded': false, 'manual_action_required': true},
        },
        options: const StepOptions(dryRun: true),
        workingDirectory: '/tmp',
      );
      final outputs = await SummarizeStep().run(ctx);
      expect(outputs, isEmpty);
      final text = sink.lines.join('\n');
      expect(text, isNot(contains('Release summary')));
      expect(text, isNot(contains('Tag:')));
      expect(text, isNot(contains('Artifact:')));
      expect(text, isNot(contains('v1.0.1+2')));
    });

    test('partial outputs are summarized gracefully', () async {
      final sink = _CaptureSink();
      final logger = Logger(sink: sink, errorSink: _CaptureSink());
      final ctx = StepContext(
        config: _config(),
        logger: logger,
        previousOutputs: const {
          'version_bump': {
            'previous_version': '1.0.0',
            'new_version': '1.0.1',
          },
          // No tag, build, notes, or upload outputs.
        },
        options: const StepOptions(),
        workingDirectory: '/tmp',
      );
      await SummarizeStep().run(ctx);
      final text = sink.lines.join('\n');
      expect(text, contains('Release summary'));
      expect(text, contains('1.0.1'));
      // Absent fields should not appear.
      expect(text, isNot(contains('Tag:')));
      expect(text, isNot(contains('Artifact:')));
      expect(text, isNot(contains('Release notes:')));
      expect(text, isNot(contains('Manual action')));
    });
  });
}
