import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../config.dart';
import '../formatters/output_formatter.dart';
import '../formatters/play_store_formatter.dart';
import '../llm/anthropic_provider.dart';
import '../llm/llm_provider.dart';
import '../llm/prompt_template.dart';
import 'step.dart';

/// Step 4 — renders the release-notes prompt, calls the LLM, parses
/// the locale-keyed JSON response, writes one file per locale via the
/// [OutputFormatter].
///
/// The LLM occasionally returns notes that exceed the formatter's
/// per-locale length limit (French and other Romance languages are
/// the recurring offenders — they translate 15-25% longer than
/// English). When that happens, this step retries up to [_maxRetries]
/// times, asking the LLM to shorten only the locales that are still
/// over budget. If retries don't converge, the files are written
/// anyway in soft mode and the over-limit locales are emitted in the
/// step's output so `HumanReviewStep` can surface them to the user.
class GenerateNotesStep extends Step {
  /// Path to the prompt asset within the shipnotes package.
  static const promptAssetPath = 'lib/src/llm/prompts/release_notes.prompt';

  /// Maximum number of *retry* attempts after the initial call. With
  /// `_maxRetries = 2`, the total budget is 1 initial + 2 retries = 3
  /// LLM calls.
  static const _maxRetries = 2;

  /// Map of ISO locale codes to their human-readable language names.
  /// Lives at the top of this file per the plan. Unknown codes in a
  /// user's config are rejected with a clear message (see [_buildValues]).
  static const localeNames = <String, String>{
    'en': 'English',
    'es': 'Spanish',
    'fr': 'French',
    'ca': 'Catalan',
    'ru': 'Russian',
    'cs': 'Czech',
  };

  final LLMProvider? _explicitProvider;
  final OutputFormatter? _explicitFormatter;
  final PromptTemplate? _explicitTemplate;

  GenerateNotesStep({
    LLMProvider? llmProvider,
    OutputFormatter? outputFormatter,
    PromptTemplate? promptTemplate,
  })  : _explicitProvider = llmProvider,
        _explicitFormatter = outputFormatter,
        _explicitTemplate = promptTemplate;

  @override
  String get name => 'generate_notes';

  @override
  int get number => 4;

  @override
  Map<String, Object?> inputsFor(StepContext context) {
    final versionOut = context.previousOutputs['version_bump'];
    final commitsOut = context.previousOutputs['collect_commits'];
    final shas = ((commitsOut?['commits'] as List?) ?? const [])
        .map((c) => (c as Map)['sha'])
        .toList();
    final formatter = _explicitFormatter ?? _defaultFormatter(context);
    return {
      'new_version': versionOut?['new_version'],
      'commit_shas': shas,
      'locales': List<String>.from(context.config.output.locales)..sort(),
      'model': context.config.llm.model,
      'max_tokens': context.config.llm.maxTokens,
      'max_chars_per_locale': formatter.maxCharsPerLocale,
      'app_name': context.config.app.name,
    };
  }

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final versionOut = context.previousOutputs['version_bump'];
    if (versionOut == null) {
      throw StateError(
        'generate_notes requires version_bump outputs — run steps in order.',
      );
    }
    final commitsOut = context.previousOutputs['collect_commits'];
    if (commitsOut == null) {
      throw StateError(
        'generate_notes requires collect_commits outputs — run steps in order.',
      );
    }
    final commits = ((commitsOut['commits'] as List?) ?? const []).cast<Map>();

    final formatter = _explicitFormatter ?? _defaultFormatter(context);
    final template = _explicitTemplate ??
        await PromptTemplate.loadFromAsset(promptAssetPath);
    final values = _buildValues(context, versionOut, commits, formatter);
    final prompt = template.render(values);

    final provider = _explicitProvider ?? _defaultProvider(context);
    final response = await provider.complete(
      prompt: prompt,
      maxTokens: context.config.llm.maxTokens,
      model: context.config.llm.model,
    );

    var localeToNotes = _parseJsonResponse(response);
    final maxChars = formatter.maxCharsPerLocale;
    var overLimit = _findOverLimit(localeToNotes, maxChars);

    for (var attempt = 1;
        attempt <= _maxRetries && overLimit.isNotEmpty;
        attempt++) {
      final summary = overLimit
          .map((e) => '${e.locale} (${e.actual} > ${e.max})')
          .join(', ');
      context.logger.info(
        '  Retry $attempt/$_maxRetries: shortening $summary',
      );
      final retryPrompt = _buildRetryPrompt(overLimit, maxChars);
      final retryResponse = await provider.complete(
        prompt: retryPrompt,
        maxTokens: context.config.llm.maxTokens,
        model: context.config.llm.model,
      );
      final shortened = _parseJsonResponse(retryResponse);
      localeToNotes = {...localeToNotes, ...shortened};
      overLimit = _findOverLimit(localeToNotes, maxChars);
    }

    if (overLimit.isNotEmpty) {
      final summary =
          overLimit.map((e) => '${e.locale} (${e.actual}/${e.max})').join(', ');
      context.logger.warn(
        'Retries did not converge; writing over-limit content for '
        'review: $summary',
      );
    }

    final newVersion = versionOut['new_version'] as String;

    // Under --dry-run, redirect output to a self-cleaning preview
    // directory (`.shipnotes/dry-run/`) instead of the real
    // version-keyed release-notes path. The version number still
    // appears in the notes *content* via the prompt template — only
    // the on-disk location differs. Clearing the directory first
    // guarantees every dry-run yields a fresh preview with no stale
    // locale files from a prior run.
    final OutputConfig effectiveConfig;
    if (context.options.dryRun) {
      final dryRunDir = Directory(
        p.join(context.workingDirectory, '.shipnotes', 'dry-run'),
      );
      if (dryRunDir.existsSync()) {
        await dryRunDir.delete(recursive: true);
      }
      effectiveConfig = OutputConfig(
        formatter: context.config.output.formatter,
        directory: p.join('.shipnotes', 'dry-run'),
        filenamePattern: context.config.output.filenamePattern,
        locales: context.config.output.locales,
      );
    } else {
      effectiveConfig = context.config.output;
    }

    final files = await formatter.write(
      localeToNotes: localeToNotes,
      version: newVersion,
      config: effectiveConfig,
      // Always soft-write at this stage — the hard check moves up the
      // stack to HumanReviewStep, which re-reads files from disk (so
      // user edits via $EDITOR are honored) and respects
      // --allow-over-limit.
      allowOverLimit: true,
    );

    return {
      'files_written': files.map((f) => f.path).toList(),
      'locale_count': localeToNotes.length,
      'max_chars_per_locale': maxChars,
      'over_limit_locales': overLimit
          .map((e) => {
                'locale': e.locale,
                'actual': e.actual,
                'max': e.max,
              })
          .toList(),
    };
  }

  static List<_OverLimit> _findOverLimit(
    Map<String, String> localeToNotes,
    int maxChars,
  ) {
    final result = <_OverLimit>[];
    for (final entry in localeToNotes.entries) {
      final length = entry.value.length;
      if (length > maxChars) {
        result.add(_OverLimit(entry.key, length, maxChars));
      }
    }
    return result;
  }

  /// Builds the follow-up prompt for over-limit locales. Inline rather
  /// than a separate `.prompt` file: the prose is short and the
  /// content is per-call dynamic.
  static String _buildRetryPrompt(List<_OverLimit> overLimit, int maxChars) {
    final lines = overLimit
        .map((e) => '  ${e.locale}: ${e.actual} (over by ${e.actual - e.max})')
        .join('\n');
    return '''
Your previous response had these locales over the $maxChars-character limit:
$lines

Return a JSON object with shortened versions of ONLY those locales (do not
include the locales that were already within budget). The shortened
versions must be under $maxChars characters each. Keep the same release-
notes content and structure; just compress aggressively — combine related
items, drop info-free adjectives, prefer verbs over noun phrases. Output
the JSON object with no preamble and no markdown fences.
''';
  }

  Map<String, String> _buildValues(
    StepContext context,
    Map<String, dynamic> versionOut,
    List<Map> commits,
    OutputFormatter formatter,
  ) {
    final locales = context.config.output.locales;
    final unknown = locales.where((l) => !localeNames.containsKey(l)).toList();
    if (unknown.isNotEmpty) {
      throw StateError(
        'Unknown locale code(s): ${unknown.join(", ")}. '
        'Add them to GenerateNotesStep.localeNames in generate_notes.dart.',
      );
    }
    final localesHuman = locales.map((l) => localeNames[l]!).join(', ');
    final localesJson = jsonEncode(locales);

    final commitList = commits.map((c) {
      final type = c['type'] as String?;
      final subject = c['subject'] as String;
      return type == null ? '- $subject' : '- $type: $subject';
    }).join('\n');

    return {
      'app_name': context.config.app.name,
      'app_description': context.config.app.description,
      'app_audience': context.config.app.audience,
      'new_version': versionOut['new_version'] as String,
      'previous_version': versionOut['previous_version'] as String,
      'max_chars': '${formatter.maxCharsPerLocale}',
      'target_chars': '${formatter.targetCharsPerLocale}',
      'locales_human': localesHuman,
      'locales_json': localesJson,
      'commit_list': commitList,
    };
  }

  /// Parses the LLM response as a `{locale: notes}` JSON object.
  /// Strips leading/trailing whitespace and any markdown fences
  /// defensively — LLMs sometimes wrap JSON in ```json``` even when
  /// told not to.
  static Map<String, String> _parseJsonResponse(String response) {
    var cleaned = response.trim();
    final fence = RegExp(
      r'^```(?:json)?\s*\n?(.*?)\n?\s*```$',
      dotAll: true,
    );
    final match = fence.firstMatch(cleaned);
    if (match != null) {
      cleaned = match.group(1)!.trim();
    }

    Object? decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (e) {
      throw StateError(
        'Failed to parse LLM response as JSON: $e\n'
        'Raw response:\n$response',
      );
    }
    if (decoded is! Map) {
      throw StateError(
        'LLM response is not a JSON object (got ${decoded.runtimeType}).\n'
        'Raw response:\n$response',
      );
    }
    final result = <String, String>{};
    for (final entry in decoded.entries) {
      final value = entry.value;
      if (value is! String) {
        throw StateError(
          'LLM response value for "${entry.key}" is not a string '
          '(got ${value.runtimeType}).\nRaw response:\n$response',
        );
      }
      result[entry.key.toString()] = value;
    }
    return result;
  }

  LLMProvider _defaultProvider(StepContext context) {
    switch (context.config.llm.provider) {
      case 'anthropic':
        return AnthropicProvider(client: http.Client());
      default:
        throw UnsupportedError(
          'Unknown LLM provider: ${context.config.llm.provider}. '
          'V1 supports: anthropic.',
        );
    }
  }

  OutputFormatter _defaultFormatter(StepContext context) {
    switch (context.config.output.formatter) {
      case 'play_store':
        return PlayStoreFormatter(baseDirectory: context.workingDirectory);
      default:
        throw UnsupportedError(
          'Unknown output formatter: ${context.config.output.formatter}. '
          'V1 supports: play_store.',
        );
    }
  }
}

class _OverLimit {
  final String locale;
  final int actual;
  final int max;

  const _OverLimit(this.locale, this.actual, this.max);
}
