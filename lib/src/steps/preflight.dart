import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../llm/anthropic_provider.dart' show missingKeyMessage;
import '../util/run_process.dart' as proc;
import 'step.dart';

export '../util/run_process.dart' show ProcessRunner;

/// Signature for the interactive gitignore prompt. Tests inject a
/// function that returns a canned yes/no.
typedef GitignorePrompt = Future<bool> Function(String question);

/// Step 1 — preflight checks. Each check is gated by its config flag.
/// All checks run (they don't short-circuit on the first failure); any
/// failure is collected and the step throws with a summary at the end.
/// The `.shipnotes/` gitignore soft check is skipped when any hard
/// check has already failed — no point prompting the user when the
/// release is about to abort anyway.
class PreflightStep extends Step {
  /// Test override for silent-capture subprocess calls (git, dart
  /// analyze, dart format). When null, production code routes through
  /// `runProcess` with the current step's logger so `--verbose` debug
  /// logging happens automatically.
  final proc.ProcessRunner? _runProcessOverride;

  /// Test override for the streaming subprocess call (`dart test` /
  /// `flutter test`). When null, production code routes through
  /// `runProcessStreaming` so output is visible live. Falls back to
  /// [_runProcessOverride] when only the silent seam is injected, so
  /// existing tests that only set `runProcess` keep working.
  final proc.ProcessRunner? _runProcessStreamingOverride;

  final Map<String, String> _environment;
  final GitignorePrompt? _gitignorePrompt;

  PreflightStep({
    proc.ProcessRunner? runProcess,
    proc.ProcessRunner? runProcessStreaming,
    Map<String, String>? environment,
    GitignorePrompt? gitignorePrompt,
  })  : _runProcessOverride = runProcess,
        _runProcessStreamingOverride = runProcessStreaming ?? runProcess,
        _environment = environment ?? Platform.environment,
        _gitignorePrompt = gitignorePrompt;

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

  Future<ProcessResult> _runStreaming(
    StepContext context,
    String executable,
    List<String> arguments,
  ) {
    final override = _runProcessStreamingOverride;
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
  String get name => 'preflight';

  @override
  int get number => 1;

  @override
  Map<String, Object?> inputsFor(StepContext context) {
    final c = context.config.pipeline;
    return {
      'require_clean_git': c.requireCleanGit,
      'require_main_branch': c.requireMainBranch,
      'run_dart_analyze': c.runDartAnalyze,
      'run_dart_format_check': c.runDartFormatCheck,
      'run_tests': c.runTests,
      'run_arb_consistency_check': c.runArbConsistencyCheck,
      'arb_directory': c.arbDirectory,
      'arb_template': c.arbTemplate,
    };
  }

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final c = context.config.pipeline;
    final failures = <String>[];

    Future<void> gated(
      bool enabled,
      String label,
      Future<void> Function() check,
    ) async {
      if (!enabled) return;
      try {
        await check();
        context.logger.success(label);
      } on _CheckFailed catch (e) {
        context.logger.failure('$label: ${e.message}');
        failures.add(label);
      } catch (e) {
        context.logger.failure('$label: $e');
        failures.add(label);
      }
    }

    await gated(
      c.requireCleanGit,
      'git clean',
      () => _checkGitClean(context),
    );
    await gated(
      c.requireMainBranch,
      'branch is main/master',
      () => _checkMainBranch(context),
    );
    await gated(
      c.runDartAnalyze,
      'dart analyze',
      () => _checkDartAnalyze(context),
    );
    await gated(
      c.runDartFormatCheck,
      'dart format --set-exit-if-changed .',
      () => _checkDartFormat(context),
    );
    await gated(c.runTests, 'tests', () => _checkTests(context));
    await gated(
      c.runArbConsistencyCheck && c.arbDirectory != null,
      'ARB consistency',
      () => _checkArbConsistency(context),
    );
    await gated(true, 'SHIPNOTES_ANTHROPIC_KEY set', () => _checkEnv());

    if (failures.isEmpty) {
      await _runGitignoreSoftCheck(context);
    }

    if (failures.isNotEmpty) {
      throw PreflightException(
        'Preflight failed: ${failures.join(", ")}',
      );
    }
    return const {};
  }

  Future<void> _checkGitClean(StepContext context) async {
    final r = await _run(context, 'git', const ['status', '--porcelain']);
    if (r.exitCode != 0) {
      throw _CheckFailed('git status failed: ${r.stderr}');
    }
    final out = (r.stdout as String).trim();
    if (out.isNotEmpty) {
      throw _CheckFailed('working tree is not clean:\n$out');
    }
  }

  Future<void> _checkMainBranch(StepContext context) async {
    final r = await _run(
      context,
      'git',
      const ['rev-parse', '--abbrev-ref', 'HEAD'],
    );
    if (r.exitCode != 0) {
      throw _CheckFailed('git rev-parse failed: ${r.stderr}');
    }
    final branch = (r.stdout as String).trim();
    if (branch != 'main' && branch != 'master') {
      throw _CheckFailed(
        'current branch is "$branch" (expected main or master)',
      );
    }
  }

  Future<void> _checkDartAnalyze(StepContext context) async {
    final r = await _run(context, 'dart', const ['analyze']);
    if (r.exitCode != 0) {
      throw _CheckFailed('dart analyze exited ${r.exitCode}\n${r.stdout}');
    }
  }

  Future<void> _checkDartFormat(StepContext context) async {
    final r = await _run(
      context,
      'dart',
      const ['format', '--set-exit-if-changed', '.'],
    );
    if (r.exitCode != 0) {
      throw _CheckFailed(
        'dart format reported changes (exit ${r.exitCode})\n${r.stdout}',
      );
    }
  }

  Future<void> _checkTests(StepContext context) async {
    final pubspecFile = File(
      p.join(context.workingDirectory, 'pubspec.yaml'),
    );
    var useFlutter = false;
    if (pubspecFile.existsSync()) {
      final content = await pubspecFile.readAsString();
      useFlutter = RegExp(r'^flutter:', multiLine: true).hasMatch(content);
    }
    final cmd = useFlutter ? 'flutter' : 'dart';
    final r = await _runStreaming(context, cmd, const ['test']);
    if (r.exitCode != 0) {
      throw _CheckFailed('$cmd test exited ${r.exitCode}');
    }
  }

  static final _placeholderPattern = RegExp(
    r'\{([a-zA-Z_][a-zA-Z0-9_]*)\}',
  );

  Future<void> _checkArbConsistency(StepContext context) async {
    final cfg = context.config.pipeline;
    if (cfg.arbTemplate == null) {
      throw _CheckFailed(
        'arb_template is required when arb_directory is set',
      );
    }
    final arbDir = Directory(
      p.join(context.workingDirectory, cfg.arbDirectory!),
    );
    if (!arbDir.existsSync()) {
      throw _CheckFailed('ARB directory not found: ${arbDir.path}');
    }
    final templateFile = File(p.join(arbDir.path, cfg.arbTemplate!));
    if (!templateFile.existsSync()) {
      throw _CheckFailed('ARB template not found: ${templateFile.path}');
    }
    final templateJson =
        jsonDecode(await templateFile.readAsString()) as Map<String, dynamic>;
    final templateKeys =
        templateJson.keys.where((k) => !k.startsWith('@')).toSet();

    final mismatches = <String>[];
    for (final entity in arbDir.listSync()) {
      if (entity is! File || !entity.path.endsWith('.arb')) continue;
      if (p.equals(entity.path, templateFile.path)) continue;
      final json =
          jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
      final keys = json.keys.where((k) => !k.startsWith('@')).toSet();
      final missing = templateKeys.difference(keys);
      final extra = keys.difference(templateKeys);
      if (missing.isNotEmpty || extra.isNotEmpty) {
        final parts = <String>[];
        if (missing.isNotEmpty) parts.add('missing=${missing.join(",")}');
        if (extra.isNotEmpty) parts.add('extra=${extra.join(",")}');
        mismatches.add('${p.basename(entity.path)}: ${parts.join(" ")}');
      }
      for (final key in templateKeys.intersection(keys)) {
        final tv = templateJson[key];
        final kv = json[key];
        if (tv is! String || kv is! String) continue;
        final tp =
            _placeholderPattern.allMatches(tv).map((m) => m.group(1)).toSet();
        final kp =
            _placeholderPattern.allMatches(kv).map((m) => m.group(1)).toSet();
        if (tp.length != kp.length || !tp.every(kp.contains)) {
          mismatches.add(
            '${p.basename(entity.path)}: key "$key" placeholders differ '
            '(template=$tp, found=$kp)',
          );
        }
      }
    }
    if (mismatches.isNotEmpty) {
      throw _CheckFailed('ARB mismatch:\n  ${mismatches.join("\n  ")}');
    }
  }

  Future<void> _checkEnv() async {
    // Future: support reading from OS credential store (keyring_desktop)
    //         and external credential helpers (e.g., `op read`, `pass`).
    //         When added, prefer them over the env var.
    final key = _environment['SHIPNOTES_ANTHROPIC_KEY'];
    if (key == null || key.isEmpty) {
      throw _CheckFailed(missingKeyMessage);
    }
  }

  Future<void> _runGitignoreSoftCheck(StepContext context) async {
    final gitignore = File(p.join(context.workingDirectory, '.gitignore'));
    if (gitignore.existsSync()) {
      final content = await gitignore.readAsString();
      final has = content
          .split(RegExp(r'\r?\n'))
          .any((l) => l.trim() == '.shipnotes/' || l.trim() == '.shipnotes');
      if (has) return;
    }
    if (context.options.dryRun) {
      // Dry-run never mutates user files. Surface the would-prompt as
      // info so the user knows the gap exists; real run will offer to
      // fix it.
      context.logger.info(
        '  [dry-run] would prompt to add .shipnotes/ to .gitignore.',
      );
      return;
    }
    if (context.options.skipConfirmation) {
      context.logger.warn(
        '.shipnotes/ is not listed in .gitignore. '
        'Skipping interactive prompt (--skip-confirmation). '
        'Consider adding it manually.',
      );
      return;
    }
    final consent = await _promptForGitignore();
    if (!consent) {
      context.logger.warn(
        '.shipnotes/ not added to .gitignore. '
        'State files may be committed accidentally.',
      );
      return;
    }
    final exists = gitignore.existsSync();
    String toWrite;
    if (!exists) {
      toWrite = '.shipnotes/\n';
    } else {
      final current = await gitignore.readAsString();
      toWrite = current.endsWith('\n') ? '.shipnotes/\n' : '\n.shipnotes/\n';
    }
    await gitignore.writeAsString(toWrite, mode: FileMode.append);
    context.logger.success('.shipnotes/ added to .gitignore');
  }

  Future<bool> _promptForGitignore() async {
    if (_gitignorePrompt != null) {
      return _gitignorePrompt('Add .shipnotes/ to .gitignore? [Y/n]');
    }
    stdout.write('Add .shipnotes/ to .gitignore? [Y/n] ');
    final line = stdin.readLineSync()?.trim().toLowerCase() ?? '';
    return line.isEmpty || line == 'y' || line == 'yes';
  }
}

class PreflightException implements Exception {
  final String message;
  PreflightException(this.message);

  @override
  String toString() => 'PreflightException: $message';
}

class _CheckFailed implements Exception {
  final String message;
  _CheckFailed(this.message);

  @override
  String toString() => message;
}
