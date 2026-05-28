import 'config.dart';
import 'logger.dart';
import 'state.dart';
import 'steps/step.dart';

/// Orchestrates a list of [Step]s in order, persisting each step's
/// output and skipping steps whose inputs haven't changed since the
/// last successful run. Stops on the first failure (step throws).
class Pipeline {
  final List<Step> steps;
  final ShipnotesConfig config;
  final Logger logger;

  /// The target repo root. State files live under
  /// `<workingDirectory>/.shipnotes/state/` and subprocess steps run
  /// with this as their cwd.
  final String workingDirectory;

  Pipeline(
    this.steps,
    this.config,
    this.logger, {
    required this.workingDirectory,
  });

  Future<PipelineResult> run({
    required StepOptions options,
    StateStore? stateStore,
  }) async {
    final store = stateStore ?? StateStore(workingDirectory: workingDirectory);

    // Dry-runs are stateless previews: they neither consult prior state
    // (so a real run's resume cache can't make a dry-run skip work the
    // user wants to preview) nor persist new state (so a dry-run can
    // never poison a subsequent real run's cache). The compute-early /
    // write-late architecture means there's no on-disk state to resume
    // from anyway — pubspec is untouched, notes go to a self-cleaning
    // dry-run directory.
    final persist = !options.dryRun;

    if (persist) {
      if (options.force) {
        await store.clearAll();
      } else if (options.forceFromStep != null) {
        await store.clearFrom(options.forceFromStep!);
      }
    }

    final previousOutputs = <String, Map<String, dynamic>>{};
    for (final step in steps) {
      logger.step(step.name);
      final start = DateTime.now();
      final context = StepContext(
        config: config,
        logger: logger,
        previousOutputs: Map.unmodifiable(previousOutputs),
        options: options,
        workingDirectory: workingDirectory,
      );
      final inputsHash = computeInputsHash(step.inputsFor(context));
      if (persist) {
        final existing = await store.read(
          step.number,
          step.name,
          expectedHash: inputsHash,
        );
        if (existing != null) {
          logger.info('  Skipping (inputs unchanged since last run).');
          logger.stepSkipped(step.name);
          previousOutputs[step.name] = existing.outputs;
          continue;
        }
      }
      final outputs = await step.run(context);
      if (persist) {
        await store.write(
          StepState(
            step: step.name,
            ranAt: DateTime.now(),
            inputsHash: inputsHash,
            outputs: outputs,
          ),
          step.number,
        );
      }
      previousOutputs[step.name] = outputs;
      if (step.isInteractive) {
        logger.stepEndInteractive(step.name);
      } else {
        logger.stepEnd(step.name, DateTime.now().difference(start));
      }
    }

    return PipelineResult(
      completedSteps: steps.length,
      stepOutputs: previousOutputs,
    );
  }
}

class PipelineResult {
  /// Number of steps that completed (including skipped ones).
  final int completedSteps;

  /// Outputs of every step that ran or was skipped, keyed by name.
  final Map<String, Map<String, dynamic>> stepOutputs;

  const PipelineResult({
    required this.completedSteps,
    required this.stepOutputs,
  });
}
