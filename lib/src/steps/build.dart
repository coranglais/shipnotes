import 'dart:io';

import 'package:path/path.dart' as p;

import '../util/run_process.dart' as proc;
import 'step.dart';

export '../util/run_process.dart' show ProcessRunner;

/// Step 7 — runs `config.pipeline.build_command`, verifies the
/// expected artifact exists, records its path and size. Production
/// default streams the build's stdout/stderr to the parent process so
/// long Flutter builds aren't mistaken for hangs; tests can inject a
/// silent-capture override and the streaming branch is bypassed.
class BuildStep implements Step {
  /// Optional test override. When null, production code routes through
  /// `runProcessStreaming` so build output is visible live.
  final proc.ProcessRunner? _runProcessOverride;

  BuildStep({proc.ProcessRunner? runProcess})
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
    return proc.runProcessStreaming(
      executable,
      arguments,
      workingDirectory: context.workingDirectory,
    );
  }

  @override
  String get name => 'build';

  @override
  int get number => 7;

  @override
  Map<String, Object?> inputsFor(StepContext context) {
    final prev = context.previousOutputs['version_bump'];
    return {
      'new_version': prev?['new_version'],
      'build_command': context.config.pipeline.buildCommand,
      'build_output': context.config.pipeline.buildOutput,
      'dry_run': context.options.dryRun,
    };
  }

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final command = context.config.pipeline.buildCommand;
    final outputPath = p.join(
      context.workingDirectory,
      context.config.pipeline.buildOutput,
    );

    if (context.options.dryRun) {
      context.logger.info('  [dry-run] would run: $command');
      context.logger.info('  [dry-run] expected artifact: $outputPath');
      return {
        'artifact_path': outputPath,
        'artifact_size_bytes': 0,
        'dry_run': true,
      };
    }

    final parts = command.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) {
      throw StateError('build_command is empty');
    }

    context.logger.info('  Running: $command');
    final r = await _run(context, parts.first, parts.skip(1).toList());
    if (r.exitCode != 0) {
      throw StateError(
        'Build failed (exit ${r.exitCode}).\n'
        'stdout:\n${r.stdout}\n'
        'stderr:\n${r.stderr}',
      );
    }

    final artifactFile = File(outputPath);
    if (!artifactFile.existsSync()) {
      throw StateError(
        'Build completed with exit 0 but artifact not found at: $outputPath',
      );
    }
    final size = await artifactFile.length();
    context.logger.info('  Artifact: $outputPath ($size bytes)');
    return {
      'artifact_path': outputPath,
      'artifact_size_bytes': size,
      'dry_run': false,
    };
  }
}
