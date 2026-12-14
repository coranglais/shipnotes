import 'dart:io';

import '../util/run_process.dart';
import 'step.dart';

/// Signature for the interactive prompt. Returns the user's line
/// (without trailing newline), or `null` if the stream ended.
typedef ReviewPrompt = Future<String?> Function(String question);

/// Signature for invoking the editor. Tests inject a no-op.
typedef EditorRunner = Future<void> Function(String editor, String path);

/// Step 5 — the one human-in-the-loop pause. Lists the generated
/// files, optionally opens the primary locale's file in `$EDITOR`,
/// then waits for an explicit `yes` before the pipeline continues.
/// Any other response (including Ctrl+D / empty / "no") aborts.
///
/// This step ignores the state cache — every invocation prompts anew
/// (see [inputsFor]). The plan's "review pause" semantics require it:
/// the user must confirm each release, even on a re-run where
/// everything else is idempotent.
class HumanReviewStep extends Step {
  final ReviewPrompt? _explicitPrompt;
  final EditorRunner? _explicitEditor;
  final Map<String, String> _environment;

  HumanReviewStep({
    ReviewPrompt? prompt,
    EditorRunner? editorRunner,
    Map<String, String>? environment,
  }) : _explicitPrompt = prompt,
       _explicitEditor = editorRunner,
       _environment = environment ?? Platform.environment;

  @override
  String get name => 'human_review';

  @override
  int get number => 5;

  @override
  bool get isInteractive => true;

  @override
  Map<String, Object?> inputsFor(StepContext context) => {
    // Force re-run every time by including a changing nonce. The
    // pipeline's skip-on-matching-hash mechanism must never skip
    // this step.
    'nonce': DateTime.now().microsecondsSinceEpoch,
  };

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final generated = context.previousOutputs['generate_notes'];
    final files = ((generated?['files_written'] as List?) ?? const [])
        .cast<String>();
    final overLimitFromGenerate =
        ((generated?['over_limit_locales'] as List?) ?? const [])
            .cast<Map>()
            .map(
              (m) => _OverLimitInfo(
                m['locale'] as String,
                m['actual'] as int,
                m['max'] as int,
              ),
            )
            .toList();
    final maxChars = generated?['max_chars_per_locale'] as int?;

    if (context.options.skipConfirmation) {
      context.logger.info('  Skipping review pause (--skip-confirmation).');
      // Even when skipping confirmation, run the hard length check
      // against the on-disk files. CI/automated runs shouldn't ship
      // over-limit content silently; --allow-over-limit is the
      // explicit escape hatch.
      _enforceLengthBudget(context, files, maxChars);
      return {
        'confirmed_at': DateTime.now().toIso8601String(),
        'skipped': true,
      };
    }

    context.logger.info('  Generated release notes:');
    for (final path in files) {
      context.logger.info('    $path');
    }

    if (overLimitFromGenerate.isNotEmpty) {
      final summary = overLimitFromGenerate
          .map((e) => '${e.locale} (${e.actual}/${e.max})')
          .join(', ');
      context.logger.warn(
        'Locales over length limit: $summary. Edit before continuing.',
      );
    }

    final editor = _environment['EDITOR'];
    if (editor != null && editor.isNotEmpty && files.isNotEmpty) {
      final answer = (await _prompt('  Open in $editor? [Y/n]'))?.trim();
      if (answer == null ||
          answer.isEmpty ||
          answer.toLowerCase() == 'y' ||
          answer.toLowerCase() == 'yes') {
        final primary = _primaryFile(files, context.config.output.locales);
        await _runEditor(editor, primary);
      }
    }

    final confirmation = (await _prompt(
      "  Proceed with commit, tag, and build? Type 'yes' to continue:",
    ))?.trim().toLowerCase();
    if (confirmation != 'yes') {
      throw HumanReviewAborted(
        'User did not confirm release — aborting pipeline.',
      );
    }
    _enforceLengthBudget(context, files, maxChars);
    return {'confirmed_at': DateTime.now().toIso8601String()};
  }

  /// Re-reads each on-disk release-notes file and checks its length
  /// against [maxChars]. Honors edits the user may have made via
  /// `$EDITOR` between the warning and the confirmation. Throws unless
  /// `--allow-over-limit` is set.
  void _enforceLengthBudget(
    StepContext context,
    List<String> files,
    int? maxChars,
  ) {
    if (maxChars == null) return;
    final stillOver = <_OverLimitInfo>[];
    for (final path in files) {
      final file = File(path);
      if (!file.existsSync()) continue;
      final length = file.readAsStringSync().length;
      if (length > maxChars) {
        stillOver.add(_OverLimitInfo(_localeFromPath(path), length, maxChars));
      }
    }
    if (stillOver.isEmpty) return;
    if (context.options.allowOverLimit) {
      final summary = stillOver
          .map((e) => '${e.locale} (${e.actual}/${e.max})')
          .join(', ');
      context.logger.warn(
        'Proceeding with over-limit content per --allow-over-limit: '
        '$summary',
      );
      return;
    }
    final summary = stillOver
        .map((e) => '${e.locale} (${e.actual}/${e.max})')
        .join(', ');
    throw HumanReviewAborted(
      'Some locales are still over the $maxChars-character limit: '
      '$summary. Edit the files to fit, or re-run with '
      '--allow-over-limit.',
    );
  }

  /// Extracts the locale code from a release-notes file path. Best
  /// effort — falls back to the bare basename when the pattern
  /// doesn't match. Used only for diagnostic messages.
  static String _localeFromPath(String path) {
    final base = path.split(RegExp(r'[\\/]')).last;
    final dot = base.indexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }

  String _primaryFile(List<String> files, List<String> locales) {
    final preferred = locales.contains('en') ? 'en' : locales.first;
    for (final path in files) {
      if (path.endsWith('/$preferred.txt') ||
          path.endsWith('\\$preferred.txt') ||
          path.contains('$preferred.')) {
        return path;
      }
    }
    return files.first;
  }

  Future<String?> _prompt(String question) async {
    if (_explicitPrompt != null) {
      return _explicitPrompt(question);
    }
    stdout.write('$question ');
    return stdin.readLineSync();
  }

  Future<void> _runEditor(String editor, String path) async {
    if (_explicitEditor != null) {
      return _explicitEditor(editor, path);
    }
    await runProcess(editor, [path]);
  }
}

class HumanReviewAborted implements Exception {
  final String message;
  HumanReviewAborted(this.message);

  @override
  String toString() => 'HumanReviewAborted: $message';
}

class _OverLimitInfo {
  final String locale;
  final int actual;
  final int max;

  const _OverLimitInfo(this.locale, this.actual, this.max);
}
