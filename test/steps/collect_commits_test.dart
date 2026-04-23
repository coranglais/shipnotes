import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/sources/commit_source.dart';
import 'package:shipnotes/src/steps/collect_commits.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:test/test.dart';

class _FakeCommitSource implements CommitSource {
  final List<Commit> commits;
  final String? tag;
  String? receivedRef;

  _FakeCommitSource({required this.commits, required this.tag});

  @override
  Future<List<Commit>> commitsSince(String? ref) async {
    receivedRef = ref;
    return commits;
  }

  @override
  Future<String?> lastReleaseTag({
    String pattern = r'^v\d+\.\d+\.\d+$',
  }) async =>
      tag;
}

ShipnotesConfig _config({List<String> skipPrefixes = const []}) =>
    ShipnotesConfig(
      app: const AppConfig(name: 'T', description: 'T', audience: 'T'),
      versionSource: const VersionSourceConfig(
        type: 'pubspec',
        path: 'pubspec.yaml',
      ),
      commitSource: CommitSourceConfig(
        type: 'git',
        skipPrefixes: skipPrefixes,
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

StepContext _ctx(ShipnotesConfig config) => StepContext(
      config: config,
      logger: Logger(level: LogLevel.error),
      previousOutputs: const {},
      options: const StepOptions(),
      workingDirectory: '/tmp',
    );

Commit _c(String subject) => Commit(
      sha: subject.hashCode.toRadixString(16),
      subject: subject,
      date: DateTime.parse('2026-04-23T10:00:00Z'),
    );

void main() {
  group('CollectCommitsStep', () {
    test('uses last release tag and includes all matching commits', () async {
      final source = _FakeCommitSource(
        tag: 'v1.0.0',
        commits: [_c('feat: one'), _c('fix: two')],
      );
      final step = CollectCommitsStep(commitSource: source);
      final out = await step.run(_ctx(_config()));
      expect(source.receivedRef, 'v1.0.0');
      expect(out['previous_tag'], 'v1.0.0');
      expect(out['count'], 2);
      expect((out['commits'] as List).length, 2);
    });

    test(
      'handles absent prior tag by passing null to commitsSince',
      () async {
        final source = _FakeCommitSource(
          tag: null,
          commits: [_c('feat: first')],
        );
        final step = CollectCommitsStep(commitSource: source);
        final out = await step.run(_ctx(_config()));
        expect(source.receivedRef, isNull);
        expect(out['previous_tag'], isNull);
        expect(out['count'], 1);
      },
    );

    test('filters out commits whose type is in skip_prefixes', () async {
      final source = _FakeCommitSource(
        tag: 'v1.0.0',
        commits: [
          _c('feat: keep'),
          _c('chore: drop'),
          _c('refactor: also drop'),
          _c('no prefix'),
          _c('fix: keep'),
        ],
      );
      final step = CollectCommitsStep(commitSource: source);
      final out = await step.run(
        _ctx(_config(skipPrefixes: const ['chore', 'refactor'])),
      );
      expect(out['count'], 3);
      final subjects =
          (out['commits'] as List).map((m) => (m as Map)['subject']).toList();
      expect(subjects, containsAll(['feat: keep', 'no prefix', 'fix: keep']));
      expect(subjects, isNot(contains('chore: drop')));
      expect(subjects, isNot(contains('refactor: also drop')));
    });

    test('zero commits after filtering still succeeds (warning only)',
        () async {
      final source = _FakeCommitSource(
        tag: 'v1.0.0',
        commits: [_c('chore: nothing'), _c('test: also nothing')],
      );
      final step = CollectCommitsStep(commitSource: source);
      final out = await step.run(
        _ctx(_config(skipPrefixes: const ['chore', 'test'])),
      );
      expect(out['count'], 0);
      expect((out['commits'] as List), isEmpty);
    });
  });
}
