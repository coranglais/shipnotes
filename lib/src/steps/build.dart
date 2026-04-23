import 'dart:io';

import 'package:path/path.dart' as p;

import 'preflight.dart' show ProcessRunner;
import 'step.dart';

/// Step 7 — runs `config.pipeline.build_command`, verifies the
/// expected artifact exists, records its path and size.
class BuildStep implements Step {
  final ProcessRunner _runProcess;

  BuildStep({ProcessRunner? runProcess})
      : _runProcess = runProcess ?? _defaultRunProcess;

  static Future<ProcessResult> _defaultRunProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) =>
      Process.run(
        executable,
        arguments,
        workingDirectory: workingDirectory,
      );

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
    final r = await _runProcess(
      parts.first,
      parts.skip(1).toList(),
      workingDirectory: context.workingDirectory,
    );
    if (r.exitCode != 0) {
      throw StateError(
        'Build failed (exit ${r.exitCode}).\n'
        'stdout:\n${r.stdout}\n'
        'stderr:\n${r.stderr}',
      );
    }
    if ((r.stdout as String).trim().isNotEmpty) {
      context.logger.debug(r.stdout as String);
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
