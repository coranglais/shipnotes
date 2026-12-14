import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/util/run_process.dart';
import 'package:test/test.dart';

/// Minimal [IOSink] that drops everything — used to suppress live
/// stream output during the streaming tests.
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

/// Minimal [Process] stand-in for the [debugSetProcessStartImpl] seam.
/// Only the four members [runProcessStreaming] actually touches are
/// implemented; everything else throws.
class _FakeProcess implements Process {
  _FakeProcess({
    Stream<List<int>>? stdoutStream,
    Stream<List<int>>? stderrStream,
    Future<int>? exitCodeFuture,
  }) : stdout = stdoutStream ?? const Stream<List<int>>.empty(),
       stderr = stderrStream ?? const Stream<List<int>>.empty(),
       _exitCode = exitCodeFuture ?? Future<int>.value(0);

  @override
  final int pid = 4242;
  @override
  final Stream<List<int>> stdout;
  @override
  final Stream<List<int>> stderr;
  final Future<int> _exitCode;

  @override
  Future<int> get exitCode => _exitCode;

  @override
  IOSink get stdin => throw UnimplementedError();

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) =>
      throw UnimplementedError();
}

void main() {
  group('runProcessStreaming', () {
    late _NullSink nullOut;
    late _NullSink nullErr;

    setUp(() {
      nullOut = _NullSink();
      nullErr = _NullSink();
    });

    tearDown(() => debugSetProcessStartImpl(null));

    test('passes runInShell == Platform.isWindows on this platform', () async {
      bool? observedRunInShell;
      debugSetProcessStartImpl((
        executable,
        arguments, {
        workingDirectory,
        required runInShell,
      }) async {
        observedRunInShell = runInShell;
        return _FakeProcess();
      });

      await runProcessStreaming(
        'flutter',
        const ['test'],
        liveStdout: nullOut,
        liveStderr: nullErr,
      );

      expect(observedRunInShell, isNotNull);
      expect(observedRunInShell, equals(Platform.isWindows));
    });

    test('propagates exit code from the underlying process', () async {
      debugSetProcessStartImpl(
        (
          executable,
          arguments, {
          workingDirectory,
          required runInShell,
        }) async => _FakeProcess(exitCodeFuture: Future<int>.value(17)),
      );

      final r = await runProcessStreaming(
        'whatever',
        const [],
        liveStdout: nullOut,
        liveStderr: nullErr,
      );
      expect(r.exitCode, 17);
    });

    test(
      'captures stdout and stderr from the streams into the result',
      () async {
        debugSetProcessStartImpl(
          (
            executable,
            arguments, {
            workingDirectory,
            required runInShell,
          }) async => _FakeProcess(
            stdoutStream: Stream<List<int>>.fromIterable([
              utf8.encode('hello '),
              utf8.encode('world'),
            ]),
            stderrStream: Stream<List<int>>.fromIterable([
              utf8.encode('warning text'),
            ]),
            exitCodeFuture: Future<int>.value(0),
          ),
        );

        final r = await runProcessStreaming(
          'whatever',
          const [],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
          liveStdout: nullOut,
          liveStderr: nullErr,
        );
        expect(r.stdout, equals('hello world'));
        expect(r.stderr, equals('warning text'));
        expect(r.exitCode, 0);
      },
    );

    test(
      'large output does not deadlock (writes past pipe-buffer size)',
      () async {
        // Linux pipe buffer ~64 KiB; Windows ~4–8 KiB. Write 256 KiB to
        // a real subprocess so we exercise actual OS pipe buffering. A
        // naive implementation that awaits process.exitCode before
        // draining stdout would block here forever once the buffer
        // filled.
        final tempDir = await Directory.systemTemp.createTemp(
          'shipnotes_streaming_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });
        final script = File(p.join(tempDir.path, 'emit.dart'));
        // Emit 256 chunks of 1 KiB each.
        await script.writeAsString('''
import 'dart:io';
void main() {
  final chunk = 'x' * 1024;
  for (var i = 0; i < 256; i++) {
    stdout.write(chunk);
  }
}
''');

        final r = await runProcessStreaming(
          'dart',
          ['run', script.path],
          liveStdout: nullOut,
          liveStderr: nullErr,
        ).timeout(const Duration(seconds: 60));

        expect(r.exitCode, 0);
        expect(
          (r.stdout as String).length,
          greaterThanOrEqualTo(256 * 1024),
          reason: 'captured stdout should match what the subprocess wrote',
        );
      },
    );

    test('forwards executable, args, and working directory', () async {
      String? observedExe;
      List<String>? observedArgs;
      String? observedCwd;
      debugSetProcessStartImpl((
        executable,
        arguments, {
        workingDirectory,
        required runInShell,
      }) async {
        observedExe = executable;
        observedArgs = arguments;
        observedCwd = workingDirectory;
        return _FakeProcess();
      });

      await runProcessStreaming(
        'flutter',
        const ['build', 'appbundle', '--release'],
        workingDirectory: '/tmp/proj',
        liveStdout: nullOut,
        liveStderr: nullErr,
      );

      expect(observedExe, equals('flutter'));
      expect(observedArgs, equals(['build', 'appbundle', '--release']));
      expect(observedCwd, equals('/tmp/proj'));
    });
  });
}
