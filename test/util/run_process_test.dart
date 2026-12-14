import 'dart:convert';
import 'dart:io';

import 'package:shipnotes/src/util/run_process.dart';
import 'package:test/test.dart';

void main() {
  group('runProcess', () {
    tearDown(() => debugSetProcessRunImpl(null));

    test('passes runInShell == Platform.isWindows on this platform', () async {
      bool? observedRunInShell;
      debugSetProcessRunImpl((
        executable,
        arguments, {
        workingDirectory,
        stdoutEncoding,
        stderrEncoding,
        required runInShell,
      }) async {
        observedRunInShell = runInShell;
        return ProcessResult(0, 0, '', '');
      });

      await runProcess('git', ['status']);

      expect(observedRunInShell, isNotNull);
      expect(observedRunInShell, equals(Platform.isWindows));
    });

    test('forwards executable, args, and working directory', () async {
      String? observedExe;
      List<String>? observedArgs;
      String? observedCwd;
      debugSetProcessRunImpl((
        executable,
        arguments, {
        workingDirectory,
        stdoutEncoding,
        stderrEncoding,
        required runInShell,
      }) async {
        observedExe = executable;
        observedArgs = arguments;
        observedCwd = workingDirectory;
        return ProcessResult(0, 0, '', '');
      });

      await runProcess('flutter', const [
        'build',
        'appbundle',
        '--release',
      ], workingDirectory: '/tmp/proj');

      expect(observedExe, equals('flutter'));
      expect(observedArgs, equals(['build', 'appbundle', '--release']));
      expect(observedCwd, equals('/tmp/proj'));
    });

    test('forwards optional stdout/stderr encodings', () async {
      Encoding? observedStdoutEnc;
      Encoding? observedStderrEnc;
      debugSetProcessRunImpl((
        executable,
        arguments, {
        workingDirectory,
        stdoutEncoding,
        stderrEncoding,
        required runInShell,
      }) async {
        observedStdoutEnc = stdoutEncoding;
        observedStderrEnc = stderrEncoding;
        return ProcessResult(0, 0, '', '');
      });

      await runProcess(
        'git',
        const ['log'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );

      expect(observedStdoutEnc, same(utf8));
      expect(observedStderrEnc, same(utf8));
    });

    test('returns the ProcessResult from the underlying impl', () async {
      debugSetProcessRunImpl(
        (
          executable,
          arguments, {
          workingDirectory,
          stdoutEncoding,
          stderrEncoding,
          required runInShell,
        }) async => ProcessResult(42, 7, 'out', 'err'),
      );

      final r = await runProcess('whatever', const []);

      expect(r.pid, 42);
      expect(r.exitCode, 7);
      expect(r.stdout, 'out');
      expect(r.stderr, 'err');
    });

    test(
      'debugSetProcessRunImpl(null) restores the real Process.run',
      () async {
        // Arrange: install a fake.
        var fakeCalled = false;
        debugSetProcessRunImpl((
          executable,
          arguments, {
          workingDirectory,
          stdoutEncoding,
          stderrEncoding,
          required runInShell,
        }) async {
          fakeCalled = true;
          return ProcessResult(0, 0, '', '');
        });
        await runProcess('echo', const ['hi']);
        expect(fakeCalled, isTrue);

        // Reset, then run a real subprocess we know exists on every
        // supported platform: `git --version`.
        debugSetProcessRunImpl(null);
        final r = await runProcess('git', const ['--version']);
        expect(r.exitCode, 0);
        expect(r.stdout.toString(), contains('git'));
      },
    );
  });
}
