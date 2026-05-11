import 'dart:io';

import '../util/run_process.dart' as proc;
import 'step.dart';

export '../util/run_process.dart' show ProcessRunner;

/// Step 6 — stages the version bump and release notes, creates a
/// single release commit, annotated tag, and pushes with
/// `--follow-tags`. Coupled intentionally per DESIGN.md §The release
/// pipeline: a half-pushed release is worse than a failed one.
class CommitAndTagStep implements Step {
  /// Optional test override. When null, production code routes through
  /// `runProcess` with the current step's logger so `--verbose` debug
  /// logging happens automatically.
  final proc.ProcessRunner? _runProcessOverride;

  CommitAndTagStep({proc.ProcessRunner? runProcess})
      : _runProcessOverride = runProcess;

  Future<ProcessResult> _run(
    StepContext context,
    String executable,
    List<String> arguments,
  ) {
    final override = _runProcessOverride;
    if (override != null) {
      return override(
        executable,
        arguments,
        workingDirectory: context.workingDirectory,
      );
    }
    return proc.runProcess(
      executable,
      arguments,
      workingDirectory: context.workingDirectory,
      logger: context.logger,
    );
  }

  @override
  String get name => 'commit_and_tag';

  @override
  int get number => 6;

  @override
  Map<String, Object?> inputsFor(StepContext context) {
    final prev = context.previousOutputs['version_bump'];
    return {
      'new_version': prev?['new_version'],
      'dry_run': context.options.dryRun,
    };
  }

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final versionOut = context.previousOutputs['version_bump'];
    if (versionOut == null) {
      throw StateError(
        'commit_and_tag requires version_bump outputs — run steps in order.',
      );
    }
    final newVersion = versionOut['new_version'] as String;
    final tag = 'v$newVersion';
    final message = 'Release $tag';
    final notesDir = context.config.output.directory.replaceAll(
      '{version}',
      newVersion,
    );
    final versionFile = context.config.versionSource.path;

    if (context.options.dryRun) {
      context.logger.info('  [dry-run] would: git add $versionFile $notesDir');
      context.logger.info('  [dry-run] would: git commit -m "$message"');
      context.logger.info('  [dry-run] would: git tag -a $tag -m "$message"');
      context.logger.info('  [dry-run] would: git push --follow-tags');
      return {'tag': tag, 'commit_sha': null, 'dry_run': true};
    }

    await _git(context, ['add', versionFile]);
    await _git(context, ['add', notesDir]);
    await _git(context, ['commit', '-m', message]);
    await _git(context, ['tag', '-a', tag, '-m', message]);

    final headResult = await _run(context, 'git', const ['rev-parse', 'HEAD']);
    if (headResult.exitCode != 0) {
      throw StateError(
        'git rev-parse HEAD failed: ${headResult.stderr}',
      );
    }
    final sha = (headResult.stdout as String).trim();

    await _git(context, ['push', '--follow-tags']);

    return {'tag': tag, 'commit_sha': sha, 'dry_run': false};
  }

  Future<void> _git(StepContext context, List<String> args) async {
    final r = await _run(context, 'git', args);
    if (r.exitCode != 0) {
      throw StateError(
        'git ${args.join(' ')} failed (exit ${r.exitCode}): ${r.stderr}',
      );
    }
  }
}
