import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Structured parting message printed after every non-shipping exit
/// (preflight failure, mid-pipeline exception, user rejection at human
/// review, or `--dry-run` completion). Lists the artifacts shipnotes
/// wrote but did not commit, plus a copy-pasteable recipe to either
/// resume or discard.
///
/// Built by [buildPartingMessage] from the state files in
/// `.shipnotes/state/` — the same files the pipeline uses for
/// resumability. State is the source of truth for which steps ran.
class PartingMessage {
  final String exitContext;
  final List<String> artifacts;
  final List<String> cleanupCommands;

  const PartingMessage({
    required this.exitContext,
    required this.artifacts,
    required this.cleanupCommands,
  });

  bool get hasArtifacts => artifacts.isNotEmpty;

  /// Multi-line text suitable for direct printing. Caller picks the
  /// logger method (info, warn, etc.).
  String render() {
    final buf = StringBuffer();
    buf.writeln(exitContext);
    if (artifacts.isNotEmpty) {
      buf.writeln();
      buf.writeln('Files written but not committed:');
      for (final a in artifacts) {
        buf.writeln('  $a');
      }
    }
    if (cleanupCommands.isNotEmpty) {
      buf.writeln();
      buf.writeln(
        'To resume: re-run shipnotes (state in .shipnotes/state/ is '
        'preserved).',
      );
      buf.writeln('To discard and start fresh:');
      for (final c in cleanupCommands) {
        buf.writeln('  $c');
      }
    }
    return buf.toString().trimRight();
  }
}

/// Inspects `.shipnotes/state/` in [workingDirectory] and assembles a
/// [PartingMessage] for the user. [exitContext] is the first line —
/// e.g. `"Dry run complete. No commits made."` or `"Pipeline failed
/// at preflight."`.
///
/// Returns a message with empty artifacts/commands when nothing's on
/// disk to clean (preflight failed before step 2, no state directory,
/// or the pipeline already completed a real commit).
PartingMessage buildPartingMessage({
  required String workingDirectory,
  required String exitContext,
}) {
  final stateDir = Directory(p.join(workingDirectory, '.shipnotes', 'state'));
  if (!stateDir.existsSync()) {
    return PartingMessage(
      exitContext: exitContext,
      artifacts: const [],
      cleanupCommands: const [],
    );
  }

  Map<String, dynamic>? outputsFor(String filename) {
    final file = File(p.join(stateDir.path, filename));
    if (!file.existsSync()) return null;
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return (json['outputs'] as Map?)?.cast<String, dynamic>();
  }

  // If commit_and_tag ran as a *real* commit (not dry-run), the
  // pubspec/release_notes artifacts are already in git. Don't list
  // them as leftovers; the user has nothing to clean up.
  final commitTagOutputs = outputsFor('06_commit_and_tag.json');
  final artifactsCommitted =
      commitTagOutputs != null && commitTagOutputs['dry_run'] == false;

  final artifacts = <String>[];
  final cleanup = <String>[];

  if (!artifactsCommitted) {
    final versionBumpOutputs = outputsFor('02_version_bump.json');
    if (versionBumpOutputs != null) {
      final prev = versionBumpOutputs['previous_version'] as String?;
      final next = versionBumpOutputs['new_version'] as String?;
      if (prev != null && next != null) {
        artifacts.add('pubspec.yaml (bumped $prev → $next)');
        cleanup.add('git checkout -- pubspec.yaml');
      }
    }

    final generateNotesOutputs = outputsFor('04_generate_notes.json');
    if (generateNotesOutputs != null) {
      final files = (generateNotesOutputs['files_written'] as List?)
          ?.cast<String>();
      if (files != null && files.isNotEmpty) {
        for (final path in files) {
          artifacts.add(p.relative(path, from: workingDirectory));
        }
        // Cleanup target is the version-specific subdirectory.
        // Derived from the first file's parent so the helper stays
        // independent of config structure and never accidentally
        // matches an unrelated `release_notes/v{old_version}/` from
        // a prior real ship.
        final firstFileDir = File(files.first).parent.path;
        final relativeDir = p.relative(firstFileDir, from: workingDirectory);
        // Normalize separators for cross-shell readability.
        final normalized = relativeDir.replaceAll(r'\', '/');
        cleanup.add('rm -rf $normalized');
      }
    }
  }

  if (artifacts.isNotEmpty) {
    cleanup.add('rm -rf .shipnotes/state/');
  }

  return PartingMessage(
    exitContext: exitContext,
    artifacts: artifacts,
    cleanupCommands: cleanup,
  );
}
