import 'step.dart';

/// Step 9 — prints a final summary pulling fields from the outputs
/// of every prior step that ran. Intentionally uses a changing
/// `inputsFor` nonce so the pipeline's skip-on-hash mechanism never
/// skips it.
///
/// Note: the plan also asks that this step run "even if a prior step
/// failed". The current `Pipeline` stops on first failure, which
/// means Summarize doesn't run on failure. The CLI layer (Task 11)
/// is the natural place to bridge this — on exception, main can
/// invoke `SummarizeStep.run` directly against whatever
/// previousOutputs the Pipeline produced before the failure. See
/// PROGRESS.md for the deferred behavior.
class SummarizeStep implements Step {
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
