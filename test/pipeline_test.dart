import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/pipeline.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:test/test.dart';

/// Minimal [IOSink] that drops everything — used to silence pipeline
/// logging in tests.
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

/// Buffering [IOSink] used to inspect what the pipeline's logger wrote.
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

class _FakeStep extends Step {
  @override
  final String name;
  @override
  final int number;
  @override
  final bool isInteractive;
  final Future<Map<String, dynamic>> Function(StepContext) runFn;
  final Map<String, Object?> Function(StepContext)? inputsFn;
  int runCount = 0;

  _FakeStep({
    required this.name,
    required this.number,
    required this.runFn,
    this.inputsFn,
    this.isInteractive = false,
  });

  @override
  Map<String, Object?> inputsFor(StepContext context) =>
      inputsFn?.call(context) ?? const {};

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    runCount += 1;
    return runFn(context);
  }
}

ShipnotesConfig _makeConfig() => const ShipnotesConfig(
      app: AppConfig(name: 'Test', description: 'Test', audience: 'Test'),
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
        buildCommand: 'echo build',
        buildOutput: 'out.aab',
        upload: UploadConfig(enabled: false),
      ),
    );

void main() {
  group('Pipeline', () {
    late Directory tempDir;
    late Logger logger;
    final config = _makeConfig();

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_pipeline_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      // Quiet logger so test output isn't noisy.
      logger = Logger(
        level: LogLevel.error,
        sink: _NullSink(),
        errorSink: _NullSink(),
      );
    });

    test('steps run in list order', () async {
      final order = <String>[];
      final steps = [
        _FakeStep(
          name: 'a',
          number: 1,
          runFn: (_) async {
            order.add('a');
            return const {};
          },
        ),
        _FakeStep(
          name: 'b',
          number: 2,
          runFn: (_) async {
            order.add('b');
            return const {};
          },
        ),
        _FakeStep(
          name: 'c',
          number: 3,
          runFn: (_) async {
            order.add('c');
            return const {};
          },
        ),
      ];
      final pipeline = Pipeline(
        steps,
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await pipeline.run(options: const StepOptions());
      expect(order, ['a', 'b', 'c']);
    });

    test('previousOutputs carries state between steps', () async {
      final steps = [
        _FakeStep(
          name: 'producer',
          number: 1,
          runFn: (_) async => {'payload': 'from_producer'},
        ),
        _FakeStep(
          name: 'consumer',
          number: 2,
          runFn: (ctx) async {
            return {
              'received': ctx.previousOutputs['producer']?['payload'],
            };
          },
        ),
      ];
      final pipeline = Pipeline(
        steps,
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      final result = await pipeline.run(options: const StepOptions());
      expect(result.stepOutputs['consumer']?['received'], 'from_producer');
    });

    test('failure in a step stops the pipeline', () async {
      final runs = <String>[];
      final steps = [
        _FakeStep(
          name: 'a',
          number: 1,
          runFn: (_) async {
            runs.add('a');
            return const {};
          },
        ),
        _FakeStep(
          name: 'b',
          number: 2,
          runFn: (_) async {
            runs.add('b');
            throw Exception('step b failed');
          },
        ),
        _FakeStep(
          name: 'c',
          number: 3,
          runFn: (_) async {
            runs.add('c');
            return const {};
          },
        ),
      ];
      final pipeline = Pipeline(
        steps,
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await expectLater(
        pipeline.run(options: const StepOptions()),
        throwsA(isA<Exception>()),
      );
      expect(runs, ['a', 'b']);
    });

    test('--force clears all state before running', () async {
      final stateDir = Directory(p.join(tempDir.path, '.shipnotes', 'state'));
      await stateDir.create(recursive: true);
      final stale = File(p.join(stateDir.path, 'stale.json'));
      await stale.writeAsString('stale contents');
      expect(stale.existsSync(), isTrue);

      final step = _FakeStep(
        name: 'a',
        number: 1,
        runFn: (_) async => const {},
      );
      final pipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await pipeline.run(options: const StepOptions(force: true));
      expect(stale.existsSync(), isFalse);
      expect(step.runCount, 1);
    });

    test('step is skipped on re-run when inputs hash matches', () async {
      final step = _FakeStep(
        name: 'a',
        number: 1,
        runFn: (_) async => {'k': 'v'},
        inputsFn: (_) => {'deterministic_input': 'same'},
      );
      final pipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await pipeline.run(options: const StepOptions());
      expect(step.runCount, 1);

      // Second run: state exists, inputs unchanged → skip.
      final result = await pipeline.run(options: const StepOptions());
      expect(step.runCount, 1);
      // Previous outputs should still be available after skip.
      expect(result.stepOutputs['a']?['k'], 'v');
    });

    test('step re-runs when inputs hash changes between runs', () async {
      var inputValue = 'first';
      final step = _FakeStep(
        name: 'a',
        number: 1,
        runFn: (_) async => {'v': inputValue},
        inputsFn: (_) => {'input': inputValue},
      );
      final pipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await pipeline.run(options: const StepOptions());
      expect(step.runCount, 1);

      inputValue = 'second';
      await pipeline.run(options: const StepOptions());
      expect(step.runCount, 2);
    });

    test('emits a <== step_name (Xs) end marker after each step', () async {
      final sink = _BufferSink();
      final inspectableLogger = Logger(
        level: LogLevel.info,
        sink: sink,
        errorSink: _NullSink(),
      );
      final step = _FakeStep(
        name: 'sample',
        number: 1,
        runFn: (_) async => const {},
      );
      final pipeline = Pipeline(
        [step],
        config,
        inspectableLogger,
        workingDirectory: tempDir.path,
      );
      await pipeline.run(options: const StepOptions());
      expect(sink.output, contains('==> sample'));
      expect(
        sink.output,
        matches(RegExp(r'<== sample \(\d+\.\d+s\)')),
        reason: 'pipeline should emit a timed end marker after the step runs',
      );
    });

    test(
      'interactive step end marker has no duration suffix',
      () async {
        final sink = _BufferSink();
        final inspectableLogger = Logger(
          level: LogLevel.info,
          sink: sink,
          errorSink: _NullSink(),
        );
        final step = _FakeStep(
          name: 'human_pause',
          number: 1,
          isInteractive: true,
          runFn: (_) async => const {},
        );
        final pipeline = Pipeline(
          [step],
          config,
          inspectableLogger,
          workingDirectory: tempDir.path,
        );
        await pipeline.run(options: const StepOptions());
        expect(sink.output, contains('==> human_pause'));
        expect(sink.output, contains('<== human_pause'));
        expect(
          sink.output,
          isNot(matches(RegExp(r'<== human_pause \(\d'))),
          reason:
              'interactive steps should not include (Xs) wall-clock duration',
        );
      },
    );

    test('dry-run skips state writes (no .shipnotes/state/ created)', () async {
      final step = _FakeStep(
        name: 'a',
        number: 1,
        runFn: (_) async => const {'k': 'v'},
      );
      final pipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await pipeline.run(options: const StepOptions(dryRun: true));
      final stateDir = Directory(p.join(tempDir.path, '.shipnotes', 'state'));
      expect(
        stateDir.existsSync(),
        isFalse,
        reason: 'dry-run must never persist state — a dry-run is a preview',
      );
    });

    test('dry-run ignores existing state from a prior real run', () async {
      // Populate state from a prior real run.
      final step = _FakeStep(
        name: 'a',
        number: 1,
        runFn: (_) async => const {'k': 'v'},
        inputsFn: (_) => const {'same': 1},
      );
      final firstPipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await firstPipeline.run(options: const StepOptions());
      expect(step.runCount, 1);

      // Now run --dry-run with identical inputs. Without dry-run state
      // isolation the matching hash would skip the step; with isolation
      // the step runs again.
      final secondPipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await secondPipeline.run(options: const StepOptions(dryRun: true));
      expect(
        step.runCount,
        2,
        reason: 'dry-run must not consult the real-run resume cache',
      );
    });

    test('emits a <== step_name skipped marker on the skip path', () async {
      // First run populates state.
      final step = _FakeStep(
        name: 'idempotent',
        number: 1,
        runFn: (_) async => const {'k': 'v'},
        inputsFn: (_) => const {'same': 1},
      );
      final firstPipeline = Pipeline(
        [step],
        config,
        logger,
        workingDirectory: tempDir.path,
      );
      await firstPipeline.run(options: const StepOptions());

      // Second run with a fresh logger sink so we can isolate the skip
      // output. State should match, so the step skips and the marker
      // should read "skipped".
      final sink = _BufferSink();
      final inspectableLogger = Logger(
        level: LogLevel.info,
        sink: sink,
        errorSink: _NullSink(),
      );
      final secondPipeline = Pipeline(
        [step],
        config,
        inspectableLogger,
        workingDirectory: tempDir.path,
      );
      await secondPipeline.run(options: const StepOptions());
      expect(sink.output, contains('<== idempotent skipped'));
      expect(
        sink.output,
        isNot(matches(RegExp(r'<== idempotent \(\d'))),
        reason: 'skipped steps should not show a duration marker',
      );
    });
  });
}
