import 'dart:io';

import 'package:args/args.dart';
import 'package:shipnotes/shipnotes.dart';
import 'package:shipnotes/src/cleanup_recipe.dart';
import 'package:shipnotes/src/steps/build.dart';
import 'package:shipnotes/src/steps/collect_commits.dart';
import 'package:shipnotes/src/steps/commit_and_tag.dart';
import 'package:shipnotes/src/steps/generate_notes.dart';
import 'package:shipnotes/src/steps/human_review.dart';
import 'package:shipnotes/src/steps/preflight.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:shipnotes/src/steps/summarize.dart';
import 'package:shipnotes/src/steps/upload.dart';
import 'package:shipnotes/src/steps/version_bump.dart';
import 'package:shipnotes/src/version.dart';

const _versionBumpMap = <String, VersionBump>{
  'patch': VersionBump.patch,
  'minor': VersionBump.minor,
  'major': VersionBump.major,
};

Future<void> main(List<String> argv) async {
  final parser = ArgParser()
    ..addOption(
      'version-bump',
      defaultsTo: 'patch',
      allowed: _versionBumpMap.keys.toList(),
      help: 'Which version component to bump.',
    )
    ..addFlag(
      'force',
      defaultsTo: false,
      help: 'Clear all pipeline state before running.',
    )
    ..addOption(
      'force-step',
      help: 'Clear state from step N onward (1-9).',
    )
    ..addFlag(
      'verbose',
      defaultsTo: false,
      help: 'Enable debug-level logging, including captured subprocess '
          'output for silent-capture call sites (git, dart analyze, dart '
          'format).',
    )
    ..addFlag(
      'dry-run',
      defaultsTo: false,
      help: 'Preview a release without irreversible side effects. Still '
          'calls the Anthropic API (spends tokens) and writes notes to '
          '.shipnotes/dry-run/ for inspection. Skips pubspec mutation, '
          'commit, tag, push, build, and upload.',
    )
    ..addFlag(
      'skip-confirmation',
      defaultsTo: false,
      help: 'Skip the human review pause.',
    )
    ..addFlag(
      'allow-over-limit',
      defaultsTo: false,
      help: 'Allow release notes that exceed the formatter per-locale length '
          'limit even after LLM retries fail to bring them within budget. '
          'Off by default; intended for explicit override only.',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      defaultsTo: false,
      negatable: false,
      help: 'Show this help and exit.',
    )
    ..addFlag(
      'version',
      abbr: 'V',
      defaultsTo: false,
      negatable: false,
      help: 'Print shipnotes version and exit.',
    );

  ArgResults parsed;
  try {
    parsed = parser.parse(argv);
  } on FormatException catch (e) {
    stderr.writeln('Error: ${e.message}\n');
    stderr.writeln('Usage: shipnotes [path/to/shipnotes.yaml] [options]\n');
    stderr.writeln(parser.usage);
    exit(1);
  }

  if (parsed['help'] as bool) {
    stdout
        .writeln('shipnotes — automated release preparation for Flutter apps');
    stdout.writeln('');
    stdout.writeln(
      'Usage: shipnotes [path/to/shipnotes.yaml] [options]',
    );
    stdout.writeln('');
    stdout.writeln(parser.usage);
    exit(0);
  }

  if (parsed['version'] as bool) {
    final version = await readShipnotesVersion();
    stdout.writeln('shipnotes $version');
    exit(0);
  }

  final configPath =
      parsed.rest.isNotEmpty ? parsed.rest.first : 'shipnotes.yaml';
  final verbose = parsed['verbose'] as bool;
  final logger = Logger(level: verbose ? LogLevel.debug : LogLevel.info);

  int? forceFromStep;
  final forceStepRaw = parsed['force-step'] as String?;
  if (forceStepRaw != null) {
    final parsedInt = int.tryParse(forceStepRaw);
    if (parsedInt == null || parsedInt < 1 || parsedInt > 9) {
      stderr.writeln('Error: --force-step must be an integer 1-9.\n');
      stderr.writeln('Usage: shipnotes [path/to/shipnotes.yaml] [options]\n');
      stderr.writeln(parser.usage);
      exit(1);
    }
    forceFromStep = parsedInt;
  }

  final options = StepOptions(
    versionBump: _versionBumpMap[parsed['version-bump'] as String]!,
    force: parsed['force'] as bool,
    forceFromStep: forceFromStep,
    dryRun: parsed['dry-run'] as bool,
    skipConfirmation: parsed['skip-confirmation'] as bool,
    allowOverLimit: parsed['allow-over-limit'] as bool,
  );

  final configFile = File(configPath);
  if (!configFile.existsSync()) {
    logger.error(
      'Config file not found: $configPath\n'
      '\n'
      'shipnotes expects a YAML config at the path you provide, or at '
      './shipnotes.yaml if no path is given. A complete example lives at '
      'example/shipnotes.yaml in this repo. To get started:\n'
      '\n'
      '  cp example/shipnotes.yaml /path/to/your-flutter-app/shipnotes.yaml\n'
      '\n'
      'See the README "Configure your project" section for the field '
      'reference.',
    );
    exit(1);
  }
  final workingDirectory = configFile.absolute.parent.path;

  if (options.dryRun) {
    logger.info('');
    logger.info(
      'Dry-run mode: previewing the release without irreversible '
      'side effects.',
    );
    logger.info('  - pubspec.yaml will not be modified.');
    logger.info(
      '  - Anthropic API will be called (spends tokens).',
    );
    logger.info(
      '  - Notes will be written to .shipnotes/dry-run/ for review.',
    );
    logger.info('  - No commit, tag, push, build, or upload.');
  }

  try {
    final config = await ShipnotesConfig.load(configFile.absolute.path);
    final steps = <Step>[
      PreflightStep(),
      VersionBumpStep(),
      CollectCommitsStep(),
      GenerateNotesStep(),
      HumanReviewStep(),
      CommitAndTagStep(),
      BuildStep(),
      UploadStep(),
      SummarizeStep(),
    ];
    final pipeline = Pipeline(
      steps,
      config,
      logger,
      workingDirectory: workingDirectory,
    );
    final result = await pipeline.run(options: options);
    if (options.dryRun) {
      _printDryRunSummary(logger, result);
    }
    exit(0);
  } catch (e) {
    logger.error(_formatException(e));
    _printParting(
      logger,
      workingDirectory,
      'Pipeline aborted: ${_formatException(e)}',
    );
    exit(1);
  }
}

/// Strips the runtime-type prefix that Dart exception `toString`s
/// commonly emit. A `PreflightException` with message `Preflight
/// failed: tests` would otherwise surface as `error: PreflightException:
/// Preflight failed: tests` — two prefixes for one error. After
/// stripping the user sees `error: Preflight failed: tests`. Raw
/// Dart errors (e.g., `StateError`) whose `toString` doesn't follow
/// the `TypeName: ` convention are returned unchanged.
String _formatException(Object e) {
  final text = e.toString();
  final prefix = '${e.runtimeType}: ';
  return text.startsWith(prefix) ? text.substring(prefix.length) : text;
}

/// Prints a parting message describing what was written but not
/// committed and offering a resume/discard recipe. No-op when there
/// are no artifacts to surface (e.g., preflight failed before any
/// step wrote state, or a real ship completed cleanly).
void _printParting(Logger logger, String workingDirectory, String context) {
  final message = buildPartingMessage(
    workingDirectory: workingDirectory,
    exitContext: context,
  );
  if (!message.hasArtifacts) return;
  logger.info('');
  logger.info(message.render());
}

/// Prints a closing summary after a successful `--dry-run`. Sources
/// what the dry-run *would have done* from step outputs — the
/// parting-message helper can't serve here because dry-runs skip
/// state writes entirely, so its state-file inspection returns
/// nothing.
void _printDryRunSummary(Logger logger, PipelineResult result) {
  final versionBump = result.stepOutputs['version_bump'];
  final previousVersion = versionBump?['previous_version'] as String?;
  final newVersion = versionBump?['new_version'] as String?;
  final notes =
      ((result.stepOutputs['generate_notes']?['files_written'] as List?) ??
              const [])
          .cast<String>();

  logger.info('');
  logger.info('========================================');
  logger.info('  Dry run complete');
  logger.info('========================================');
  if (newVersion != null) {
    final from = previousVersion != null ? ' (from $previousVersion)' : '';
    logger.info('  Version preview: $newVersion$from');
    logger.info('  (pubspec.yaml was NOT modified)');
  }
  if (notes.isNotEmpty) {
    logger.info('  Notes preview (.shipnotes/dry-run/):');
    for (final path in notes) {
      logger.info('    - $path');
    }
  }
  logger.info('');
  logger.info('  No commit, tag, push, build, or upload happened.');
  logger.info('  Re-run without --dry-run when ready to ship.');
  logger.info('========================================');
}
