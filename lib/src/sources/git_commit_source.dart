import 'dart:convert';

import '../logger.dart';
import '../util/run_process.dart';
import 'commit_source.dart';

/// Git implementation of [CommitSource]. Shells out to `git` via
/// [runProcess] (the cross-platform `Process.run` wrapper that handles
/// `runInShell` correctly on Windows). Uses ASCII control characters
/// as field and record separators so arbitrary commit subjects
/// round-trip safely.
///
/// Note: the separators are `\x1f` (Unit Separator) and `\x1e` (Record
/// Separator), not `\x00` — argv strings are NUL-terminated on every
/// platform we target, so embedding `\x00` in a `--format` arg
/// truncates it before git even sees it.
class GitCommitSource implements CommitSource {
  /// Working directory for the `git` subprocess — the target repo root.
  final String workingDirectory;

  /// Optional logger. When provided, captured stdout/stderr from each
  /// `git` invocation are emitted at debug level so `--verbose` works
  /// uniformly with the rest of the silent-capture call sites.
  final Logger? logger;

  GitCommitSource({required this.workingDirectory, this.logger});

  static const _recordSep = '\x1e'; // ASCII record separator
  static const _fieldSep = '\x1f'; // ASCII unit separator

  @override
  Future<List<Commit>> commitsSince(String? ref) async {
    final format = '%H$_fieldSep%s$_fieldSep%b$_fieldSep%aI$_recordSep';
    final range = ref == null ? 'HEAD' : '$ref..HEAD';
    final result = await runProcess(
      'git',
      ['log', range, '--format=$format'],
      workingDirectory: workingDirectory,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
      logger: logger,
    );
    if (result.exitCode != 0) {
      throw GitException(
        'git log failed (exit ${result.exitCode}): ${result.stderr}',
      );
    }
    return _parseLog(result.stdout as String);
  }

  static List<Commit> _parseLog(String output) {
    final commits = <Commit>[];
    for (final raw in output.split(_recordSep)) {
      final record = raw.trim();
      if (record.isEmpty) continue;
      final fields = record.split(_fieldSep);
      if (fields.length < 4) continue;
      final body = fields[2].trim();
      commits.add(
        Commit(
          sha: fields[0],
          subject: fields[1],
          body: body.isEmpty ? null : body,
          date: DateTime.parse(fields[3]),
        ),
      );
    }
    return commits;
  }

  /// The default [pattern] accepts both `v1.2.3` and `v1.2.3+45`. The
  /// pipeline's `CommitAndTagStep` writes tags as `v{version}` with the
  /// pubspec build number included, so the suffix must be optional here
  /// or a shipnotes-written tag would never be found on the next run and
  /// every release after the first would silently collect full history.
  @override
  Future<String?> lastReleaseTag({
    String pattern = r'^v\d+\.\d+\.\d+(\+\d+)?$',
  }) async {
    final result = await runProcess(
      'git',
      ['tag', '--list', '--sort=-version:refname'],
      workingDirectory: workingDirectory,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
      logger: logger,
    );
    if (result.exitCode != 0) {
      throw GitException(
        'git tag failed (exit ${result.exitCode}): ${result.stderr}',
      );
    }
    final output = (result.stdout as String).trim();
    if (output.isEmpty) return null;
    final re = RegExp(pattern);
    for (final line in output.split(RegExp(r'\r?\n'))) {
      final tag = line.trim();
      if (tag.isEmpty) continue;
      if (re.hasMatch(tag)) return tag;
    }
    return null;
  }
}

class GitException implements Exception {
  final String message;
  GitException(this.message);

  @override
  String toString() => 'GitException: $message';
}
