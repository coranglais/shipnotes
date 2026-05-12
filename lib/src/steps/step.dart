import '../config.dart';
import '../logger.dart';
import '../sources/version_source.dart';

/// Base class for every pipeline step.
///
/// Each step owns a [name] (for logging + state filename) and a
/// [number] (1-9) that orders state files on disk. [run] is invoked
/// by the [Pipeline] with a [StepContext] and returns a map of
/// outputs that is persisted for resumability and fed to subsequent
/// steps via [StepContext.previousOutputs].
///
/// [inputsFor] declares the config/option values that affect this
/// step's result — the pipeline hashes these to decide whether a
/// prior run's state is still valid. The default is an empty map
/// (meaning: inputs never change, state is always reusable). Steps
/// whose behavior depends on configurable values should override.
abstract class Step {
  String get name;
  int get number;

  /// Whether this step blocks on human input. Interactive steps have
  /// their wall-clock duration suppressed in the pipeline's `<==` end
  /// marker — measuring how long a human took to make tea is noise,
  /// not signal. Defaults to `false`.
  bool get isInteractive => false;

  Map<String, Object?> inputsFor(StepContext context) => const {};

  Future<Map<String, dynamic>> run(StepContext context);
}

/// Everything a [Step] needs to do its job.
class StepContext {
  final ShipnotesConfig config;
  final Logger logger;

  /// Outputs of steps that have already run, keyed by step name.
  final Map<String, Map<String, dynamic>> previousOutputs;

  final StepOptions options;

  /// The target repo root. All subprocesses (git, dart, flutter) and
  /// file operations are relative to this directory — not shipnotes'
  /// own directory.
  final String workingDirectory;

  const StepContext({
    required this.config,
    required this.logger,
    required this.previousOutputs,
    required this.options,
    required this.workingDirectory,
  });
}

/// Per-run flags derived from CLI args.
class StepOptions {
  /// When true, the pipeline clears all persisted state before running.
  final bool force;

  /// When non-null, clears state from the given step number onward.
  final int? forceFromStep;

  final bool dryRun;
  final bool skipConfirmation;
  final VersionBump versionBump;

  /// When true, suppresses the hard safety check in `HumanReviewStep`
  /// that aborts if any locale is still over the formatter's
  /// `maxCharsPerLocale` after retries and review. Off by default. The
  /// LLM retry path is independent of this flag — retries always run;
  /// the flag only controls what happens when retries don't converge
  /// and the user confirms over-limit content anyway.
  final bool allowOverLimit;

  const StepOptions({
    this.force = false,
    this.forceFromStep,
    this.dryRun = false,
    this.skipConfirmation = false,
    this.versionBump = VersionBump.patch,
    this.allowOverLimit = false,
  });
}
