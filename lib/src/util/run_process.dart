import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../logger.dart';

/// Signature for an injectable child-process runner. Steps and sources
/// accept a `ProcessRunner` so tests can supply canned results without
/// spawning real processes.
///
/// Kept intentionally narrow (no `logger`, no encodings): the typedef
/// is a *test seam*. Production code paths bypass the seam when they
/// need the helper's extra parameters — see [runProcess] and the
/// `_run`/`_runStreaming` dispatchers in each step.
typedef ProcessRunner =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
    });

/// Test-only signature for the underlying [Process.run] implementation,
/// exposing `runInShell` so the `runProcess` unit tests can assert that
/// `runInShell: Platform.isWindows` is forwarded correctly. Not part of
/// the public surface — only [debugSetProcessRunImpl] uses it.
typedef ProcessRunImpl =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      Encoding? stdoutEncoding,
      Encoding? stderrEncoding,
      required bool runInShell,
    });

/// Test-only signature for the underlying [Process.start] implementation,
/// used by [runProcessStreaming]. Exposes `runInShell` so the streaming
/// unit tests can assert the same `runInShell: Platform.isWindows`
/// contract without spawning a real process.
typedef ProcessStartImpl =
    Future<Process> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      required bool runInShell,
    });

Future<ProcessResult> _defaultRunImpl(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
  required bool runInShell,
}) => Process.run(
  executable,
  arguments,
  workingDirectory: workingDirectory,
  stdoutEncoding: stdoutEncoding ?? systemEncoding,
  stderrEncoding: stderrEncoding ?? systemEncoding,
  runInShell: runInShell,
);

Future<Process> _defaultStartImpl(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  required bool runInShell,
}) => Process.start(
  executable,
  arguments,
  workingDirectory: workingDirectory,
  runInShell: runInShell,
);

ProcessRunImpl _runImpl = _defaultRunImpl;
ProcessStartImpl _startImpl = _defaultStartImpl;

/// Test seam for [runProcess]. Install a fake [Process.run]-like
/// function so tests can inspect the arguments (including `runInShell`)
/// without actually spawning a process. Pass `null` in `tearDown` to
/// restore the real [Process.run].
void debugSetProcessRunImpl(ProcessRunImpl? impl) {
  _runImpl = impl ?? _defaultRunImpl;
}

/// Test seam for [runProcessStreaming]. Install a fake
/// [Process.start]-like function so tests can inspect `runInShell` and
/// supply canned stdout/stderr streams + an exit code without spawning
/// a real process. Pass `null` in `tearDown` to restore the real
/// [Process.start].
void debugSetProcessStartImpl(ProcessStartImpl? impl) {
  _startImpl = impl ?? _defaultStartImpl;
}

/// Spawns a child process for a PATH-resolved executable (silent
/// capture). Sets `runInShell: Platform.isWindows`.
///
/// On Windows, Dart's [Process.run] does not consult `PATHEXT`, so a
/// bare name like `flutter` is resolved to the Unix shell script
/// `flutter` (which can't execute on Windows) instead of `flutter.bat`.
/// The result is `ProcessException: The system cannot find the file
/// specified`. Setting `runInShell: true` delegates resolution to
/// `cmd.exe`, which honors `PATHEXT` and finds `.bat`/`.cmd` entries
/// correctly. On POSIX `runInShell` is `false`, preserving direct
/// `exec` semantics and avoiding shell-quoting surprises.
///
/// See https://github.com/dart-lang/sdk/issues/37751 for upstream
/// context.
///
/// If [logger] is supplied, captured stdout and stderr are logged at
/// debug level on completion. This centralizes the `--verbose` behavior
/// across every silent-capture call site (preflight's git/dart calls,
/// commit_and_tag's git calls, git_commit_source's git calls). At
/// non-debug log levels the writes are no-ops.
Future<ProcessResult> runProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
  Logger? logger,
}) async {
  final result = await _runImpl(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    stdoutEncoding: stdoutEncoding,
    stderrEncoding: stderrEncoding,
    runInShell: Platform.isWindows,
  );
  if (logger != null) {
    final out = (result.stdout as Object?)?.toString() ?? '';
    if (out.trim().isNotEmpty) logger.debug(out);
    final err = (result.stderr as Object?)?.toString() ?? '';
    if (err.trim().isNotEmpty) logger.debug(err);
  }
  return result;
}

/// Spawns a child process and pipes its stdout/stderr through to the
/// parent's stdout/stderr in real time while also capturing both into
/// in-memory buffers. Returns a [ProcessResult] reconstructed from the
/// captured bytes so callers can keep their existing exit-code /
/// error-message handling.
///
/// Use for long-running subprocesses (`flutter test`, `flutter build`)
/// where silent capture is indistinguishable from a hang. Short calls
/// (`git status`, `dart analyze`, etc.) should keep using [runProcess]
/// to keep the log clean.
///
/// The streams are drained concurrently with the `exitCode` await — a
/// naive `await process.exitCode` before draining would deadlock once
/// the OS pipe buffer fills (typically 64 KiB on Linux, ~4–8 KiB on
/// Windows).
///
/// [liveStdout] and [liveStderr] receive the streamed bytes. Default
/// to the process's [stdout] and [stderr] so production output goes
/// to the parent terminal; tests pass null-like sinks to suppress
/// stream pollution in test logs.
///
/// [logger] is accepted for signature symmetry with [runProcess] but
/// intentionally unused: captured output has already been streamed
/// live to [liveStdout]/[liveStderr], so a `--verbose` debug log would
/// duplicate it.
Future<ProcessResult> runProcessStreaming(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
  IOSink? liveStdout,
  IOSink? liveStderr,
  Logger? logger,
}) async {
  final outSink = liveStdout ?? stdout;
  final errSink = liveStderr ?? stderr;
  final process = await _startImpl(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    runInShell: Platform.isWindows,
  );
  final stdoutBuf = BytesBuilder(copy: false);
  final stderrBuf = BytesBuilder(copy: false);
  final stdoutDone = process.stdout.listen((chunk) {
    outSink.add(chunk);
    stdoutBuf.add(chunk);
  }).asFuture<void>();
  final stderrDone = process.stderr.listen((chunk) {
    errSink.add(chunk);
    stderrBuf.add(chunk);
  }).asFuture<void>();
  final exitCode = await process.exitCode;
  await stdoutDone;
  await stderrDone;
  final outText = (stdoutEncoding ?? systemEncoding).decode(
    stdoutBuf.takeBytes(),
  );
  final errText = (stderrEncoding ?? systemEncoding).decode(
    stderrBuf.takeBytes(),
  );
  return ProcessResult(process.pid, exitCode, outText, errText);
}
