import 'dart:convert';
import 'dart:io';

import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/sources/version_source.dart';
import 'package:shipnotes/src/steps/commit_and_tag.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:test/test.dart';

/// Records writeVersion calls and short-circuits the unused interface
/// members. Lets CommitAndTag's late-write be exercised without setting
/// up a real pubspec on disk.
class _RecordingVersionSource implements VersionSource {
  final List<String> writes = [];

  @override
  Future<String> currentVersion() async => throw UnimplementedError();

  @override
  Future<String> nextVersion(VersionBump bump) async =>
      throw UnimplementedError();

  @override
  Future<void> writeVersion(String newVersion) async {
    writes.add(newVersion);
  }

  @override
  Future<String> bumpVersion(VersionBump bump) async =>
      throw UnimplementedError();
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
    directory: 'release_notes/v{version}/',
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
    buildCommand: 'echo build',
    buildOutput: 'out.aab',
    upload: UploadConfig(enabled: false),
  ),
);

StepContext _ctx({bool dryRun = false, String newVersion = '1.2.4+46'}) =>
    StepContext(
      config: _config(),
      logger: Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      ),
      previousOutputs: {
        'version_bump': {
          'previous_version': '1.2.3+45',
          'new_version': newVersion,
        },
      },
      options: StepOptions(dryRun: dryRun),
      workingDirectory: '/tmp',
    );

/// A recording [ProcessRunner] that captures each call and returns
/// canned results keyed by `"exe arg1 arg2 ..."`.
class _Recorder {
  final Map<String, ProcessResult> canned;
  final List<List<String>> calls = [];

  _Recorder(this.canned);

  ProcessRunner get run =>
      (String exe, List<String> args, {String? workingDirectory}) async {
        calls.add([exe, ...args]);
        final key = '$exe ${args.join(" ")}';
        final result = canned[key];
        if (result == null) {
          throw StateError('Unexpected subprocess: $key');
        }
        return result;
      };
}

ProcessResult ok([String stdout = '']) => ProcessResult(0, 0, stdout, '');

ProcessResult fail(int code, {String stderr = ''}) =>
    ProcessResult(0, code, '', stderr);

void main() {
  group('CommitAndTagStep', () {
    test(
      'happy path: write pubspec, add, commit, tag, rev-parse, push',
      () async {
        final rec = _Recorder({
          'git add pubspec.yaml': ok(),
          'git add release_notes/v1.2.4+46/': ok(),
          'git commit -m Release v1.2.4+46': ok(),
          'git tag -a v1.2.4+46 -m Release v1.2.4+46': ok(),
          'git rev-parse HEAD': ok('abc123def\n'),
          'git push --follow-tags': ok(),
        });
        final versionSource = _RecordingVersionSource();
        final step = CommitAndTagStep(
          runProcess: rec.run,
          versionSource: versionSource,
        );
        final out = await step.run(_ctx());
        expect(out['tag'], 'v1.2.4+46');
        expect(out['commit_sha'], 'abc123def');
        expect(out['dry_run'], false);
        // The bumped version was written here, not at step 2.
        expect(versionSource.writes, ['1.2.4+46']);
        // Verify command sequence.
        expect(rec.calls.map((c) => '${c.first} ${c[1]}').toList(), [
          'git add',
          'git add',
          'git commit',
          'git tag',
          'git rev-parse',
          'git push',
        ]);
      },
    );

    test('writes pubspec before the first git add', () async {
      final orderedEvents = <String>[];
      Future<ProcessResult> orderTrackingRunner(
        String exe,
        List<String> args, {
        String? workingDirectory,
      }) async {
        orderedEvents.add('$exe ${args.join(" ")}');
        if (exe == 'git' && args.first == 'rev-parse') {
          return ok('sha\n');
        }
        return ok();
      }

      final versionSource = _RecordingVersionSource();
      // Splice in a writeVersion event marker before the call lands.
      // The recording source already captures the call; we want
      // *ordering* relative to subprocesses, so wrap it.
      final orderingSource = _OrderingVersionSource(
        underlying: versionSource,
        recordCall: () => orderedEvents.add('writeVersion'),
      );
      final step = CommitAndTagStep(
        runProcess: orderTrackingRunner,
        versionSource: orderingSource,
      );
      await step.run(_ctx());
      expect(
        orderedEvents.first,
        'writeVersion',
        reason: 'pubspec must be written before any git subprocess runs',
      );
      expect(versionSource.writes, ['1.2.4+46']);
    });

    test(
      'dry-run: no subprocess calls, no pubspec write, output marked',
      () async {
        final rec = _Recorder(const {});
        final versionSource = _RecordingVersionSource();
        final step = CommitAndTagStep(
          runProcess: rec.run,
          versionSource: versionSource,
        );
        final out = await step.run(_ctx(dryRun: true));
        expect(rec.calls, isEmpty);
        expect(
          versionSource.writes,
          isEmpty,
          reason: 'dry-run must not call writeVersion on the source',
        );
        expect(out['tag'], 'v1.2.4+46');
        expect(out['commit_sha'], isNull);
        expect(out['dry_run'], true);
      },
    );

    test('a failing git command aborts the step with its stderr', () async {
      final rec = _Recorder({
        'git add pubspec.yaml': ok(),
        'git add release_notes/v1.2.4+46/': ok(),
        'git commit -m Release v1.2.4+46': fail(1, stderr: 'nothing to commit'),
      });
      final step = CommitAndTagStep(
        runProcess: rec.run,
        versionSource: _RecordingVersionSource(),
      );
      await expectLater(
        step.run(_ctx()),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('nothing to commit'),
          ),
        ),
      );
    });

    test(
      'throws if version_bump output is absent (out-of-order run)',
      () async {
        final rec = _Recorder(const {});
        final step = CommitAndTagStep(
          runProcess: rec.run,
          versionSource: _RecordingVersionSource(),
        );
        final bareCtx = StepContext(
          config: _config(),
          logger: Logger(
            level: LogLevel.error,
            sink: _NullSink(),
            errorSink: _NullSink(),
          ),
          previousOutputs: const {},
          options: const StepOptions(),
          workingDirectory: '/tmp',
        );
        await expectLater(step.run(bareCtx), throwsA(isA<StateError>()));
      },
    );
  });
}

/// Wraps a [_RecordingVersionSource] to also tag the ordering relative
/// to subprocess calls, so the "writes pubspec before the first git
/// add" test can assert sequence.
class _OrderingVersionSource implements VersionSource {
  final _RecordingVersionSource underlying;
  final void Function() recordCall;

  _OrderingVersionSource({required this.underlying, required this.recordCall});

  @override
  Future<String> currentVersion() async => underlying.currentVersion();

  @override
  Future<String> nextVersion(VersionBump bump) async =>
      underlying.nextVersion(bump);

  @override
  Future<void> writeVersion(String newVersion) async {
    recordCall();
    await underlying.writeVersion(newVersion);
  }

  @override
  Future<String> bumpVersion(VersionBump bump) async =>
      underlying.bumpVersion(bump);
}
