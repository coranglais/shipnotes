import 'step.dart';

/// Step 9 — prints a success-path summary box pulling fields from the
/// outputs of every prior step. The `inputsFor` nonce changes on every
/// invocation so the pipeline's skip-on-hash mechanism never skips it
/// (a "release happened" box is not a thing the user wants cached).
///
/// Failure-path UX lives elsewhere: the parting message in
/// `bin/shipnotes.dart` inspects `.shipnotes/state/` and emits a
/// structured "what was written but not committed" list with a
/// cleanup recipe. That design organically replaced the original
/// plan's "Summarize also runs on failure" semantic — the parting
/// message gives users the actionable cleanup info a partial summary
/// box would lack, so wiring SummarizeStep into the failure path now
/// would duplicate, not improve, the failure-path UX.
class SummarizeStep extends Step {
  @override
  String get name => 'summarize';

  @override
  int get number => 9;

  @override
  Map<String, Object?> inputsFor(StepContext context) => {
        'nonce': DateTime.now().microsecondsSinceEpoch,
      };

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    if (context.options.dryRun) {
      // Under --dry-run the closing UX is owned by `_printDryRunSummary`
      // in `bin/shipnotes.dart`, which has accurate visibility into
      // what the dry-run *would have done*. The Release summary box
      // here would otherwise show phantom Tag and Artifact lines —
      // CommitAndTagStep and BuildStep populate those output fields
      // even on the dry-run branch — and a redundant Version/Notes
      // copy of what the dry-run summary already prints.
      return const {};
    }
    final prev = context.previousOutputs;
    final version = prev['version_bump']?['new_version'] as String?;
    final previousVersion =
        prev['version_bump']?['previous_version'] as String?;
    final tag = prev['commit_and_tag']?['tag'] as String?;
    final commitSha = prev['commit_and_tag']?['commit_sha'] as String?;
    final artifact = prev['build']?['artifact_path'] as String?;
    final artifactSize = prev['build']?['artifact_size_bytes'] as int?;
    final notes =
        ((prev['generate_notes']?['files_written'] as List?) ?? const [])
            .cast<String>();
    final manualAction =
        prev['upload']?['manual_action_required'] as bool? ?? false;

    context.logger.info('');
    context.logger.info('========================================');
    context.logger.info('  Release summary');
    context.logger.info('========================================');
    if (version != null) {
      final from = previousVersion != null ? ' (from $previousVersion)' : '';
      context.logger.info('  Version:  $version$from');
    }
    if (tag != null) {
      context.logger.info('  Tag:      $tag');
    }
    if (commitSha != null) {
      context.logger.info('  Commit:   $commitSha');
    }
    if (artifact != null) {
      final sizeStr = artifactSize != null ? ' ($artifactSize bytes)' : '';
      context.logger.info('  Artifact: $artifact$sizeStr');
    }
    if (notes.isNotEmpty) {
      context.logger.info('  Release notes:');
      for (final n in notes) {
        context.logger.info('    - $n');
      }
    }
    if (manualAction) {
      context.logger.info('');
      context.logger
          .info('  !! Manual action required — see upload step above.');
    }
    context.logger.info('========================================');
    return const {};
  }
}
