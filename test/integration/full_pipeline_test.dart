import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/shipnotes.dart';
import 'package:shipnotes/src/steps/build.dart';
import 'package:shipnotes/src/steps/collect_commits.dart';
import 'package:shipnotes/src/steps/commit_and_tag.dart';
import 'package:shipnotes/src/steps/generate_notes.dart';
import 'package:shipnotes/src/steps/human_review.dart';
import 'package:shipnotes/src/steps/preflight.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:shipnotes/src/steps/summarize.dart';
import 'package:shipnotes/src/steps/upload.dart';
import 'package:shipnotes/src/steps/version_bump.dart';
import 'package:test/test.dart';

Future<void> _run(String cwd, String cmd, List<String> args) async {
  final result = await Process.run(cmd, args, workingDirectory: cwd);
  if (result.exitCode != 0) {
    throw StateError(
      'Command failed in $cwd: $cmd ${args.join(" ")}\n'
      'stdout: ${result.stdout}\nstderr: ${result.stderr}',
    );
  }
}

class _MockLLMProvider implements LLMProvider {
  final List<String> _responses;
  int _callCount = 0;
  _MockLLMProvider(String response) : _responses = [response];

  /// Returns successive responses on successive `complete` calls.
  /// Falls back to the last response if the list runs out.
  _MockLLMProvider.sequenced(List<String> responses)
      : _responses = List.from(responses);

  int get callCount => _callCount;

  @override
  Future<String> complete({
    required String prompt,
    required int maxTokens,
    String? model,
  }) async {
    final idx =
        _callCount < _responses.length ? _callCount : _responses.length - 1;
    _callCount++;
    return _responses[idx];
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

/// Repeated fixture setup. Returns the fixture's working dir; the
/// bare-origin dir is registered with `addTearDown` internally.
Future<String> _setupFixture({
  required String pubspecVersion,
}) async {
  final fixtureDir = await Directory.systemTemp.createTemp(
    'shipnotes_integration_',
  );
  final originDir = await Directory.systemTemp.createTemp(
    'shipnotes_origin_',
  );
  addTearDown(() async {
    if (fixtureDir.existsSync()) {
      await fixtureDir.delete(recursive: true);
    }
    if (originDir.existsSync()) {
      await originDir.delete(recursive: true);
    }
  });

  await _run(originDir.path, 'git', ['init', '--bare', '-b', 'main']);

  await File(p.join(fixtureDir.path, 'pubspec.yaml')).writeAsString('''
name: fixture_app
description: A test fixture used by the shipnotes V1 integration test.
version: $pubspecVersion

environment:
  sdk: '>=3.5.0 <4.0.0'
''');

  await File(p.join(fixtureDir.path, 'shipnotes.yaml')).writeAsString('''
app:
  name: FixtureApp
  description: A test fixture for the shipnotes end-to-end pipeline.
  audience: test runners

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git
  skip_prefixes: [chore, test]
  include_body: false

output:
  formatter: play_store
  directory: release_notes/v{version}/
  filename_pattern: "{locale}.txt"
  locales: [en, es]

llm:
  provider: anthropic
  model: claude-opus-4-7
  max_tokens: 2000

pipeline:
  require_clean_git: true
  require_main_branch: true
  run_dart_analyze: false
  run_dart_format_check: false
  run_tests: false
  run_arb_consistency_check: true
  arb_directory: lib/l10n/
  arb_template: app_en.arb
  build_command: echo fake-build
  build_output: build/app/outputs/bundle/release/app-release.aab
  upload:
    enabled: false
''');

  final l10nDir = Directory(p.join(fixtureDir.path, 'lib', 'l10n'));
  await l10nDir.create(recursive: true);
  await File(p.join(l10nDir.path, 'app_en.arb')).writeAsString(
    jsonEncode({'hello': 'Hello', 'goodbye': 'Goodbye'}),
  );
  await File(p.join(l10nDir.path, 'app_es.arb')).writeAsString(
    jsonEncode({'hello': 'Hola', 'goodbye': 'Adios'}),
  );

  await File(p.join(fixtureDir.path, '.gitignore')).writeAsString(
    '.dart_tool/\nbuild/\n.shipnotes/\n',
  );

  await _run(fixtureDir.path, 'git', ['init', '-q', '-b', 'main']);
  await _run(fixtureDir.path, 'git', ['config', 'user.email', 'test@test.com']);
  await _run(fixtureDir.path, 'git', ['config', 'user.name', 'Test']);
  await _run(fixtureDir.path, 'git', ['config', 'commit.gpgsign', 'false']);
  await _run(fixtureDir.path, 'git', ['add', '.']);
  await _run(
      fixtureDir.path, 'git', ['commit', '-q', '-m', 'chore: initial fixture']);
  await _run(
      fixtureDir.path, 'git', ['remote', 'add', 'origin', originDir.path]);
  await _run(fixtureDir.path, 'git', ['push', '-u', 'origin', 'main']);

  Future<void> addCommit(String subject) async {
    final scratch = File(p.join(fixtureDir.path, 'scratch.txt'));
    await scratch.writeAsString(
      DateTime.now().microsecondsSinceEpoch.toString(),
    );
    await _run(fixtureDir.path, 'git', ['add', 'scratch.txt']);
    await _run(fixtureDir.path, 'git', ['commit', '-q', '-m', subject]);
  }

  await addCommit('feat: add amazing new capability');
  await addCommit('fix: resolve the annoying bug');
  await addCommit('chore: bump internal deps');
  await addCommit('test: add unit tests for foo');
  await addCommit('feat: another user-visible improvement');
  await addCommit('fix: edge-case handling');

  return fixtureDir.path;
}

List<Step> _buildSteps({
  required LLMProvider provider,
  required String buildOutput,
}) {
  Future<ProcessResult> fakeBuildRunner(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) async {
    final artifact = File(p.join(workingDirectory!, buildOutput));
    await Directory(artifact.parent.path).create(recursive: true);
    await artifact.writeAsString('fake-aab-bytes');
    return ProcessResult(0, 0, 'fake-build', '');
  }

  return [
    PreflightStep(environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'fake-key'}),
    VersionBumpStep(),
    CollectCommitsStep(),
    GenerateNotesStep(llmProvider: provider),
    HumanReviewStep(),
    CommitAndTagStep(),
    BuildStep(runProcess: fakeBuildRunner),
    UploadStep(),
    SummarizeStep(),
  ];
}

void main() {
  test(
    'full pipeline end-to-end — V1 acceptance contract',
    () async {
      final fixtureDir = await Directory.systemTemp.createTemp(
        'shipnotes_integration_',
      );
      final originDir = await Directory.systemTemp.createTemp(
        'shipnotes_origin_',
      );
      addTearDown(() async {
        if (fixtureDir.existsSync()) {
          await fixtureDir.delete(recursive: true);
        }
        if (originDir.existsSync()) {
          await originDir.delete(recursive: true);
        }
      });

      // --- Set up a bare remote so `git push --follow-tags` works. ---
      await _run(originDir.path, 'git', ['init', '--bare', '-b', 'main']);

      // --- Write fixture files. ---
      await File(p.join(fixtureDir.path, 'pubspec.yaml')).writeAsString('''
name: fixture_app
description: A test fixture used by the shipnotes V1 integration test.
version: 0.1.0+1

environment:
  sdk: '>=3.5.0 <4.0.0'
''');

      await File(p.join(fixtureDir.path, 'shipnotes.yaml')).writeAsString('''
app:
  name: FixtureApp
  description: A test fixture for the shipnotes end-to-end pipeline.
  audience: test runners

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git
  skip_prefixes: [chore, test]
  include_body: false

output:
  formatter: play_store
  directory: release_notes/v{version}/
  filename_pattern: "{locale}.txt"
  locales: [en, es]

llm:
  provider: anthropic
  model: claude-opus-4-7
  max_tokens: 2000

pipeline:
  require_clean_git: true
  require_main_branch: true
  run_dart_analyze: false
  run_dart_format_check: false
  run_tests: false
  run_arb_consistency_check: true
  arb_directory: lib/l10n/
  arb_template: app_en.arb
  build_command: echo fake-build
  build_output: build/app/outputs/bundle/release/app-release.aab
  upload:
    enabled: false
''');

      final l10nDir = Directory(p.join(fixtureDir.path, 'lib', 'l10n'));
      await l10nDir.create(recursive: true);
      await File(p.join(l10nDir.path, 'app_en.arb')).writeAsString(
        jsonEncode({'hello': 'Hello', 'goodbye': 'Goodbye'}),
      );
      await File(p.join(l10nDir.path, 'app_es.arb')).writeAsString(
        jsonEncode({'hello': 'Hola', 'goodbye': 'Adios'}),
      );

      await File(p.join(fixtureDir.path, '.gitignore')).writeAsString(
        '.dart_tool/\nbuild/\n.shipnotes/\n',
      );

      // --- Initialize git and commit the fixture. ---
      await _run(fixtureDir.path, 'git', ['init', '-q', '-b', 'main']);
      await _run(fixtureDir.path, 'git', [
        'config',
        'user.email',
        'test@test.com',
      ]);
      await _run(fixtureDir.path, 'git', ['config', 'user.name', 'Test']);
      await _run(fixtureDir.path, 'git', [
        'config',
        'commit.gpgsign',
        'false',
      ]);
      await _run(fixtureDir.path, 'git', ['add', '.']);
      await _run(fixtureDir.path, 'git', [
        'commit',
        '-q',
        '-m',
        'chore: initial fixture',
      ]);
      await _run(fixtureDir.path, 'git', [
        'remote',
        'add',
        'origin',
        originDir.path,
      ]);
      await _run(fixtureDir.path, 'git', ['push', '-u', 'origin', 'main']);

      // --- Seed a few varied commits post-initial. ---
      Future<void> addCommit(String subject) async {
        final scratch = File(p.join(fixtureDir.path, 'scratch.txt'));
        await scratch.writeAsString(
          DateTime.now().microsecondsSinceEpoch.toString(),
        );
        await _run(fixtureDir.path, 'git', ['add', 'scratch.txt']);
        await _run(fixtureDir.path, 'git', ['commit', '-q', '-m', subject]);
      }

      await addCommit('feat: add amazing new capability');
      await addCommit('fix: resolve the annoying bug');
      await addCommit('chore: bump internal deps'); // filtered
      await addCommit('test: add unit tests for foo'); // filtered
      await addCommit('feat: another user-visible improvement');
      await addCommit('fix: edge-case handling');

      // --- Build the pipeline. ---
      final config = await ShipnotesConfig.load(
        p.join(fixtureDir.path, 'shipnotes.yaml'),
      );
      final logger = Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      );

      // First LLM response: en is fine, es is deliberately over the
      // 500-char limit (Romance-language verbosity simulated). Exercises
      // the auto-retry path end-to-end through the pipeline.
      final initialResponse = jsonEncode({
        'en': 'New:\n- Added amazing new capability\n- Added another '
            'user-visible improvement\n\nFixed:\n- Resolved annoying '
            'bug\n- Edge-case handling',
        'es': 'a' * 600,
      });
      final retryResponse = jsonEncode({
        'es': 'Nuevo:\n- Añadida capacidad increible\n- Añadida otra '
            'mejora visible\n\nCorregido:\n- Resuelto error molesto\n'
            '- Manejo de caso limite',
      });
      final mockProvider = _MockLLMProvider.sequenced([
        initialResponse,
        retryResponse,
      ]);

      // Mock the build subprocess: produce the expected artifact file.
      Future<ProcessResult> fakeBuildRunner(
        String executable,
        List<String> arguments, {
        String? workingDirectory,
      }) async {
        final artifact = File(
          p.join(
            workingDirectory!,
            config.pipeline.buildOutput,
          ),
        );
        await Directory(artifact.parent.path).create(recursive: true);
        await artifact.writeAsString('fake-aab-bytes');
        return ProcessResult(0, 0, 'fake-build', '');
      }

      final steps = <Step>[
        PreflightStep(
            environment: const {'SHIPNOTES_ANTHROPIC_KEY': 'fake-key'}),
        VersionBumpStep(),
        CollectCommitsStep(),
        GenerateNotesStep(llmProvider: mockProvider),
        HumanReviewStep(),
        CommitAndTagStep(),
        BuildStep(runProcess: fakeBuildRunner),
        UploadStep(),
        SummarizeStep(),
      ];

      final pipeline = Pipeline(
        steps,
        config,
        logger,
        workingDirectory: fixtureDir.path,
      );

      // --- Run the pipeline. ---
      final result = await pipeline.run(
        options: const StepOptions(skipConfirmation: true),
      );

      // --- Assert: version bumped correctly in pubspec.yaml. ---
      final pubspecContent = await File(
        p.join(fixtureDir.path, 'pubspec.yaml'),
      ).readAsString();
      expect(pubspecContent, contains('version: 0.1.1+2'));

      // --- Assert: release notes files exist with expected content. ---
      final enFile = File(
        p.join(fixtureDir.path, 'release_notes', 'v0.1.1+2', 'en.txt'),
      );
      final esFile = File(
        p.join(fixtureDir.path, 'release_notes', 'v0.1.1+2', 'es.txt'),
      );
      expect(enFile.existsSync(), isTrue);
      expect(esFile.existsSync(), isTrue);
      expect(await enFile.readAsString(), contains('amazing new capability'));
      expect(
        await esFile.readAsString(),
        contains('capacidad increible'),
      );

      // --- Assert: release commit created. ---
      final logResult = await Process.run(
        'git',
        ['log', '--oneline', '-1'],
        workingDirectory: fixtureDir.path,
      );
      expect(logResult.stdout.toString(), contains('Release v0.1.1+2'));

      // --- Assert: annotated tag created. ---
      final tagResult = await Process.run(
        'git',
        ['tag', '--list'],
        workingDirectory: fixtureDir.path,
      );
      expect(tagResult.stdout.toString(), contains('v0.1.1+2'));

      // --- Assert: build artifact exists. ---
      final artifactFile = File(
        p.join(fixtureDir.path, config.pipeline.buildOutput),
      );
      expect(artifactFile.existsSync(), isTrue);
      expect(await artifactFile.readAsString(), 'fake-aab-bytes');

      // --- Assert: state files written for every step. ---
      final stateDir = Directory(
        p.join(fixtureDir.path, '.shipnotes', 'state'),
      );
      expect(stateDir.existsSync(), isTrue);
      final stateFiles = stateDir
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .toList()
        ..sort();
      expect(stateFiles, [
        '01_preflight.json',
        '02_version_bump.json',
        '03_collect_commits.json',
        '04_generate_notes.json',
        '05_human_review.json',
        '06_commit_and_tag.json',
        '07_build.json',
        '08_upload.json',
        '09_summarize.json',
      ]);

      // --- Assert: pipeline reported all 9 steps complete. ---
      expect(result.completedSteps, 9);
      expect(
        result.stepOutputs['version_bump']?['new_version'],
        '0.1.1+2',
      );
      expect(result.stepOutputs['commit_and_tag']?['tag'], 'v0.1.1+2');
      expect(
        result.stepOutputs['generate_notes']?['locale_count'],
        2,
      );

      // --- Assert: retry path was exercised end-to-end. ---
      // Initial call returned an over-limit es; second call shortened
      // it. callCount should be 2 (1 initial + 1 retry).
      expect(mockProvider.callCount, 2);
      // After the retry, no locales should remain over the limit.
      expect(
        result.stepOutputs['generate_notes']?['over_limit_locales'],
        isEmpty,
      );
      // The final es.txt is the shortened version from the retry, not
      // the 600-char overflow from the initial response.
      expect(await esFile.readAsString(), contains('capacidad increible'));
      expect((await esFile.readAsString()).length, lessThanOrEqualTo(500));
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    '--dry-run leaves pubspec, release_notes/, and state untouched',
    () async {
      final fixturePath = await _setupFixture(pubspecVersion: '0.1.0+1');
      final pubspecPath = p.join(fixturePath, 'pubspec.yaml');
      final pubspecBefore = await File(pubspecPath).readAsString();

      final mockProvider = _MockLLMProvider(
        jsonEncode({'en': 'short', 'es': 'corto'}),
      );
      final config = await ShipnotesConfig.load(
        p.join(fixturePath, 'shipnotes.yaml'),
      );
      final pipeline = Pipeline(
        _buildSteps(
          provider: mockProvider,
          buildOutput: config.pipeline.buildOutput,
        ),
        config,
        Logger(
          level: LogLevel.error,
          sink: _NullSink(),
          errorSink: _NullSink(),
        ),
        workingDirectory: fixturePath,
      );

      await pipeline.run(
        options: const StepOptions(dryRun: true, skipConfirmation: true),
      );

      // pubspec.yaml is byte-for-byte unchanged.
      expect(
        await File(pubspecPath).readAsString(),
        pubspecBefore,
        reason: 'dry-run must not mutate pubspec.yaml — that was the root '
            'cause of the double-bump and tag/content-mismatch bugs',
      );

      // No `release_notes/` directory anywhere — the real path is
      // version-keyed, so absence proves notes did not land at the
      // real ship destination.
      expect(
        Directory(p.join(fixturePath, 'release_notes')).existsSync(),
        isFalse,
      );

      // Notes did land in the preview directory.
      final dryRunDir = Directory(
        p.join(fixturePath, '.shipnotes', 'dry-run'),
      );
      expect(dryRunDir.existsSync(), isTrue);
      final dryRunFiles = dryRunDir
          .listSync()
          .whereType<File>()
          .map((f) => p.basename(f.path))
          .toList()
        ..sort();
      expect(dryRunFiles, ['en.txt', 'es.txt']);

      // No checkpoint state was persisted.
      expect(
        Directory(p.join(fixturePath, '.shipnotes', 'state')).existsSync(),
        isFalse,
        reason: 'dry-run must not poison the real-run resume cache',
      );

      // No release commit, no tag.
      final lastCommit = await Process.run(
        'git',
        ['log', '--oneline', '-1'],
        workingDirectory: fixturePath,
      );
      expect(
        lastCommit.stdout.toString(),
        isNot(contains('Release')),
        reason: 'dry-run must not commit',
      );
      final tags = await Process.run(
        'git',
        ['tag', '--list'],
        workingDirectory: fixturePath,
      );
      expect(tags.stdout.toString().trim(), isEmpty);
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    'dry-run followed by real run produces a single, correct bump '
    '(no double-bump regression)',
    () async {
      // This is the regression test for the pre-fix bug surfaced in
      // the V1 readiness audit: under the old behavior, a --dry-run
      // would write 0.1.0+1 → 0.1.1+2 in pubspec, and a subsequent
      // real run could then bump 0.1.1+2 → 0.1.2+3 (double-bump) or
      // produce a tag/content mismatch. After the fix, dry-run leaves
      // pubspec untouched, so the real run reads the original version
      // and the tag matches the committed pubspec content.
      final fixturePath = await _setupFixture(pubspecVersion: '0.1.0+1');
      final pubspecPath = p.join(fixturePath, 'pubspec.yaml');

      final config = await ShipnotesConfig.load(
        p.join(fixturePath, 'shipnotes.yaml'),
      );
      final logger = Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      );

      // --- Dry-run first. ---
      final dryRunProvider = _MockLLMProvider(
        jsonEncode({'en': 'preview', 'es': 'vista previa'}),
      );
      final dryRunPipeline = Pipeline(
        _buildSteps(
          provider: dryRunProvider,
          buildOutput: config.pipeline.buildOutput,
        ),
        config,
        logger,
        workingDirectory: fixturePath,
      );
      await dryRunPipeline.run(
        options: const StepOptions(dryRun: true, skipConfirmation: true),
      );

      // --- Real run with a fresh pipeline. ---
      final realProvider = _MockLLMProvider(
        jsonEncode({'en': 'released', 'es': 'lanzado'}),
      );
      final realPipeline = Pipeline(
        _buildSteps(
          provider: realProvider,
          buildOutput: config.pipeline.buildOutput,
        ),
        config,
        logger,
        workingDirectory: fixturePath,
      );
      await realPipeline.run(
        options: const StepOptions(skipConfirmation: true),
      );

      // pubspec was bumped exactly once: 0.1.0+1 → 0.1.1+2.
      // Anything else (e.g. 0.1.2+3) indicates the double-bump bug.
      expect(
        await File(pubspecPath).readAsString(),
        contains('version: 0.1.1+2'),
        reason: 'real run after dry-run must bump from the original '
            'version, not from a dry-run mutation',
      );

      // Tag matches what was committed.
      final tags = await Process.run(
        'git',
        ['tag', '--list'],
        workingDirectory: fixturePath,
      );
      expect(tags.stdout.toString(), contains('v0.1.1+2'));
      expect(
        tags.stdout.toString(),
        isNot(contains('v0.1.2+3')),
        reason: 'no double-bump',
      );

      // Real-run release notes are version-keyed at v0.1.1+2.
      expect(
        Directory(p.join(fixturePath, 'release_notes', 'v0.1.1+2'))
            .existsSync(),
        isTrue,
      );
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
