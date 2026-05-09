import 'dart:convert';
import 'dart:io';

/// Signature for an injectable child-process runner. Steps and sources
/// accept a `ProcessRunner` so tests can supply canned results without
/// spawning real processes.
typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
});

/// Test-only signature for the underlying [Process.run] implementation,
/// exposing `runInShell` so the unit test in
/// `test/util/run_process_test.dart` can assert that [runProcess]
/// passes `runInShell: Platform.isWindows`. Not part of the public
/// surface — only [debugSetProcessRunImpl] uses it.
typedef ProcessRunImpl = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
  required bool runInShell,
});

Future<ProcessResult> _defaultImpl(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
  required bool runInShell,
}) =>
    Process.run(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      stdoutEncoding: stdoutEncoding ?? systemEncoding,
      stderrEncoding: stderrEncoding ?? systemEncoding,
      runInShell: runInShell,
    );

ProcessRunImpl _impl = _defaultImpl;

/// Test seam. Install a fake [Process.run]-like function so tests can
/// inspect the arguments (including `runInShell`) without actually
/// spawning a process. Pass `null` in `tearDown` to restore the real
/// [Process.run].
void debugSetProcessRunImpl(ProcessRunImpl? impl) {
  _impl = impl ?? _defaultImpl;
}

/// Spawns a child process for an executable resolved by PATH name
/// (e.g. `git`, `dart`, `flutter`). Sets `runInShell: Platform.isWindows`.
///
/// On Windows, Dart's [Process.run] does not consult `PATHEXT`, so a
/// bare name like `flutter` is resolved to the Unix shell script
/// `flutter` (which can't execute on Windows) instead of `flutter.bat`.
/// The result is `ProcessException: The system cannot find the file
/// specified`. Setting `runInShell: true` delegates resolution to
/// `cmd.exe`, which honors `PATHEXT` and finds `.bat`/`.cmd` entries
/// correctly.
///
/// On POSIX systems `runInShell` is `false`, preserving direct `exec`
/// semantics and avoiding shell-quoting surprises.
///
/// See https://github.com/dart-lang/sdk/issues/37751 for upstream
/// context. Discovered in shipnotes during the first Windows dry-run
/// against the Cuando repo: `flutter test` (preflight) and
/// `flutter build appbundle --release` (build) both failed before
/// this fix landed.
Future<ProcessResult> runProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
}) =>
    _impl(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      stdoutEncoding: stdoutEncoding,
      stderrEncoding: stderrEncoding,
      runInShell: Platform.isWindows,
    );
