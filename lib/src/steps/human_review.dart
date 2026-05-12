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
  })  : _explicitPrompt = prompt,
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
    if (context.options.skipConfirmation) {
      context.logger.info('  Skipping review pause (--skip-confirmation).');
      return {
        'confirmed_at': DateTime.now().toIso8601String(),
        'skipped': true,
      };
    }

    final generated = context.previousOutputs['generate_notes'];
    final files =
        ((generated?['files_written'] as List?) ?? const []).cast<String>();

    context.logger.info('  Generated release notes:');
    for (final path in files) {
      context.logger.info('    $path');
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
    ))
        ?.trim()
        .toLowerCase();
    if (confirmation != 'yes') {
      throw HumanReviewAborted(
        'User did not confirm release — aborting pipeline.',
      );
    }
    return {'confirmed_at': DateTime.now().toIso8601String()};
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
