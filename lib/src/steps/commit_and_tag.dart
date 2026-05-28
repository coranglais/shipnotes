import 'dart:io';

import 'package:path/path.dart' as p;

import '../sources/pubspec_version_source.dart';
import '../sources/version_source.dart';
import '../util/run_process.dart' as proc;
import 'step.dart';

export '../util/run_process.dart' show ProcessRunner;

/// Step 6 — writes the bumped version into the version source, stages
/// the version bump and release notes, creates a single release commit,
/// annotated tag, and pushes with `--follow-tags`. Coupled intentionally
/// per DESIGN.md §The release pipeline: a half-pushed release is worse
/// than a failed one. The version write lives here (not in
/// [VersionBumpStep]) so a dry-run or an aborted human review never
/// mutates the version file on disk.
class CommitAndTagStep extends Step {
  /// Optional test override. When null, production code routes through
  /// `runProcess` with the current step's logger so `--verbose` debug
  /// logging happens automatically.
  final proc.ProcessRunner? _runProcessOverride;

  /// Optional test override for the late-write [VersionSource]. When
  /// null, a source is constructed from `config.versionSource` at run
  /// time — mirroring [VersionBumpStep].
  final VersionSource? _explicitVersionSource;

  CommitAndTagStep({
    proc.ProcessRunner? runProcess,
    VersionSource? versionSource,
  })  : _runProcessOverride = runProcess,
        _explicitVersionSource = versionSource;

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
      context.logger
          .info('  [dry-run] would: write version $newVersion to $versionFile');
      context.logger.info('  [dry-run] would: git add $versionFile $notesDir');
      context.logger.info('  [dry-run] would: git commit -m "$message"');
      context.logger.info('  [dry-run] would: git tag -a $tag -m "$message"');
      context.logger.info('  [dry-run] would: git push --follow-tags');
      return {'tag': tag, 'commit_sha': null, 'dry_run': true};
    }

    // Late write — pairs with VersionBumpStep's compute-only behavior.
    // The pubspec is mutated here, immediately before the `git add` that
    // stages it for the release commit. Until this line runs, dry-run
    // and aborted-review paths leave the file untouched.
    final versionSource = _versionSourceFor(context);
    await versionSource.writeVersion(newVersion);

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

  VersionSource _versionSourceFor(StepContext context) {
    final explicit = _explicitVersionSource;
    if (explicit != null) return explicit;
    final cfg = context.config.versionSource;
    switch (cfg.type) {
      case 'pubspec':
        return PubspecVersionSource(
          pubspecPath: p.join(context.workingDirectory, cfg.path),
        );
      default:
        throw UnsupportedError(
          'Unknown version source type: ${cfg.type}. V1 supports: pubspec.',
        );
    }
  }
}
