import 'dart:io';

import 'package:yaml/yaml.dart';

import 'llm/locale_names.dart';

/// Thrown when `shipnotes.yaml` is missing, malformed, or contains
/// unknown / invalid keys. [path] points at the YAML location of the
/// offending key when known (e.g., `"app"`, `"pipeline.upload"`).
class ConfigException implements Exception {
  final String message;
  final String? path;

  const ConfigException(this.message, {this.path});

  @override
  String toString() {
    if (path != null && path!.isNotEmpty) {
      return 'ConfigException [$path]: $message';
    }
    return 'ConfigException: $message';
  }
}

class AppConfig {
  /// Human-readable app name, passed to the LLM.
  final String name;

  /// One-sentence description of the app, passed to the LLM.
  final String description;

  /// Audience and tone guidance, passed to the LLM.
  final String audience;

  const AppConfig({
    required this.name,
    required this.description,
    required this.audience,
  });

  static AppConfig _fromYaml(Map map, String path) {
    final s = _Section(map, path);
    final c = AppConfig(
      name: s.requiredString('name'),
      description: s.requiredString('description'),
      audience: s.requiredString('audience'),
    );
    s.ensureNoExtras();
    return c;
  }
}

class VersionSourceConfig {
  /// Supported `type` values. V1 ships `pubspec` only.
  static const validTypes = ['pubspec'];

  final String type;

  /// Path to the version-carrying file, relative to the target repo root.
  final String path;

  const VersionSourceConfig({required this.type, required this.path});

  static VersionSourceConfig _fromYaml(Map map, String sectionPath) {
    final s = _Section(map, sectionPath);
    final type = s.requiredString('type');
    if (!validTypes.contains(type)) {
      throw ConfigException(
        'Invalid version_source type "$type". Valid options: ${validTypes.join(", ")}',
        path: sectionPath,
      );
    }
    final pathValue = s.requiredString('path');
    s.ensureNoExtras();
    return VersionSourceConfig(type: type, path: pathValue);
  }
}

class CommitSourceConfig {
  /// Supported `type` values. V1 ships `git` only.
  static const validTypes = ['git'];

  final String type;

  /// Conventional-commit prefixes whose commits are excluded from
  /// release notes generation. Defaults to an empty list.
  final List<String> skipPrefixes;

  /// Whether to include the commit body (not just subject) in the list
  /// passed to the LLM. Defaults to `false`.
  final bool includeBody;

  const CommitSourceConfig({
    required this.type,
    required this.skipPrefixes,
    required this.includeBody,
  });

  static CommitSourceConfig _fromYaml(Map map, String path) {
    final s = _Section(map, path);
    final type = s.requiredString('type');
    if (!validTypes.contains(type)) {
      throw ConfigException(
        'Invalid commit_source type "$type". Valid options: ${validTypes.join(", ")}',
        path: path,
      );
    }
    final skipPrefixes = s.optionalStringListWithDefault(
      'skip_prefixes',
      const [],
    );
    final includeBody = s.optionalBoolWithDefault('include_body', false);
    s.ensureNoExtras();
    return CommitSourceConfig(
      type: type,
      skipPrefixes: skipPrefixes,
      includeBody: includeBody,
    );
  }
}

class OutputConfig {
  /// Supported `formatter` values. V1 ships `play_store` only.
  static const validFormatters = ['play_store'];

  final String formatter;

  /// Directory pattern for release note output. `{version}` is
  /// interpolated at write time.
  final String directory;

  /// Filename pattern per locale. `{locale}` is interpolated.
  /// Defaults to `"{locale}.txt"`.
  final String filenamePattern;

  /// List of ISO locale codes to generate notes for.
  final List<String> locales;

  const OutputConfig({
    required this.formatter,
    required this.directory,
    required this.filenamePattern,
    required this.locales,
  });

  static OutputConfig _fromYaml(Map map, String path) {
    // Per-locale length limits moved out of config and into the
    // OutputFormatter (PlayStoreFormatter declares 500). Detect old
    // configs and surface a friendly migration message before the
    // generic unknown-key handler would do so.
    if (map.containsKey('max_chars_per_locale')) {
      throw ConfigException(
        "The 'max_chars_per_locale' field has moved out of config — "
        'per-locale length limits are now owned by the OutputFormatter '
        '(PlayStoreFormatter declares 500). Remove this line from your '
        'shipnotes.yaml.',
        path: path,
      );
    }
    final s = _Section(map, path);
    final formatter = s.requiredString('formatter');
    if (!validFormatters.contains(formatter)) {
      throw ConfigException(
        'Invalid output formatter "$formatter". Valid options: ${validFormatters.join(", ")}',
        path: path,
      );
    }
    final directory = s.requiredString('directory');
    final filenamePattern = s.optionalStringWithDefault(
      'filename_pattern',
      '{locale}.txt',
    );
    final locales = s.requiredStringList('locales');
    // Validate at load time so misconfigured locales surface before
    // preflight — otherwise the user pays the preflight cost (which can
    // include a slow `flutter test`) before hitting the runtime check
    // in step 4.
    final unknownLocales = locales
        .where((l) => !localeNames.containsKey(l))
        .toList();
    if (unknownLocales.isNotEmpty) {
      final supported = (localeNames.keys.toList()..sort()).join(', ');
      throw ConfigException(
        "Unknown locale code(s) in 'locales': "
        '${unknownLocales.join(", ")}. Supported: $supported. To add '
        'support for a new locale, add it to localeNames in '
        'lib/src/llm/locale_names.dart.',
        path: path,
      );
    }
    s.ensureNoExtras();
    return OutputConfig(
      formatter: formatter,
      directory: directory,
      filenamePattern: filenamePattern,
      locales: locales,
    );
  }
}

class LlmConfig {
  /// Supported `provider` values. V1 ships `anthropic` only.
  static const validProviders = ['anthropic'];

  final String provider;

  /// Model ID. Defaults to `claude-opus-4-7`.
  final String model;

  /// Max tokens in the LLM response. Defaults to `2000`.
  final int maxTokens;

  const LlmConfig({
    required this.provider,
    required this.model,
    required this.maxTokens,
  });

  static LlmConfig _fromYaml(Map map, String path) {
    final s = _Section(map, path);
    final provider = s.requiredString('provider');
    if (!validProviders.contains(provider)) {
      throw ConfigException(
        'Invalid llm provider "$provider". Valid options: ${validProviders.join(", ")}',
        path: path,
      );
    }
    final model = s.optionalStringWithDefault('model', 'claude-opus-4-7');
    final maxTokens = s.optionalIntWithDefault('max_tokens', 2000);
    s.ensureNoExtras();
    return LlmConfig(provider: provider, model: model, maxTokens: maxTokens);
  }
}

class UploadConfig {
  /// Whether the upload step attempts to publish automatically.
  /// Defaults to `false`. V1 stubs the step regardless.
  final bool enabled;

  const UploadConfig({required this.enabled});

  static UploadConfig _fromYaml(Map map, String path) {
    final s = _Section(map, path);
    final enabled = s.optionalBoolWithDefault('enabled', false);
    s.ensureNoExtras();
    return UploadConfig(enabled: enabled);
  }
}

class PipelineConfig {
  /// Defaults to `true`.
  final bool requireCleanGit;

  /// Defaults to `true`.
  final bool requireMainBranch;

  /// Defaults to `true`.
  final bool runDartAnalyze;

  /// Defaults to `true`.
  final bool runDartFormatCheck;

  /// Defaults to `true`.
  final bool runTests;

  /// Defaults to `true`, but no-ops if [arbDirectory] is `null`.
  final bool runArbConsistencyCheck;

  /// Directory containing `.arb` files. If `null`, the ARB consistency
  /// check is skipped silently.
  final String? arbDirectory;

  /// Template ARB filename whose keys every other ARB must match.
  /// Required when [arbDirectory] is set.
  final String? arbTemplate;

  final String buildCommand;

  /// Path to the expected build artifact, relative to the target repo.
  final String buildOutput;

  final UploadConfig upload;

  const PipelineConfig({
    required this.requireCleanGit,
    required this.requireMainBranch,
    required this.runDartAnalyze,
    required this.runDartFormatCheck,
    required this.runTests,
    required this.runArbConsistencyCheck,
    required this.arbDirectory,
    required this.arbTemplate,
    required this.buildCommand,
    required this.buildOutput,
    required this.upload,
  });

  static PipelineConfig _fromYaml(Map map, String path) {
    final s = _Section(map, path);
    final requireCleanGit = s.optionalBoolWithDefault(
      'require_clean_git',
      true,
    );
    final requireMainBranch = s.optionalBoolWithDefault(
      'require_main_branch',
      true,
    );
    final runDartAnalyze = s.optionalBoolWithDefault('run_dart_analyze', true);
    final runDartFormatCheck = s.optionalBoolWithDefault(
      'run_dart_format_check',
      true,
    );
    final runTests = s.optionalBoolWithDefault('run_tests', true);
    final runArbConsistencyCheck = s.optionalBoolWithDefault(
      'run_arb_consistency_check',
      true,
    );
    final arbDirectory = s.optionalString('arb_directory');
    final arbTemplate = s.optionalString('arb_template');
    // Validate at load time so the pairing failure surfaces before
    // preflight runs — otherwise the user pays the preflight cost only
    // to be told a config field was missing.
    if (arbDirectory != null && arbTemplate == null) {
      throw ConfigException(
        "Field 'arb_template' is required when 'arb_directory' is "
        "set. Either name the source-of-truth .arb file (e.g., "
        "'app_en.arb'), or remove 'arb_directory' to disable the ARB "
        'consistency check.',
        path: path,
      );
    }
    final buildCommand = s.requiredString('build_command');
    final buildOutput = s.requiredString('build_output');
    final uploadMap = s.optionalMap('upload');
    s.ensureNoExtras();

    final upload = uploadMap != null
        ? UploadConfig._fromYaml(uploadMap, '$path.upload')
        : const UploadConfig(enabled: false);

    return PipelineConfig(
      requireCleanGit: requireCleanGit,
      requireMainBranch: requireMainBranch,
      runDartAnalyze: runDartAnalyze,
      runDartFormatCheck: runDartFormatCheck,
      runTests: runTests,
      runArbConsistencyCheck: runArbConsistencyCheck,
      arbDirectory: arbDirectory,
      arbTemplate: arbTemplate,
      buildCommand: buildCommand,
      buildOutput: buildOutput,
      upload: upload,
    );
  }
}

class ShipnotesConfig {
  final AppConfig app;
  final VersionSourceConfig versionSource;
  final CommitSourceConfig commitSource;
  final OutputConfig output;
  final LlmConfig llm;
  final PipelineConfig pipeline;

  const ShipnotesConfig({
    required this.app,
    required this.versionSource,
    required this.commitSource,
    required this.output,
    required this.llm,
    required this.pipeline,
  });

  /// Loads and validates `shipnotes.yaml` from [filePath]. Throws
  /// [ConfigException] on any structural error.
  static Future<ShipnotesConfig> load(String filePath) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw ConfigException('Config file not found: $filePath');
    }
    final content = await file.readAsString();
    final Object? yaml = loadYaml(content);
    if (yaml == null) {
      throw ConfigException('Config file is empty: $filePath');
    }
    if (yaml is! Map) {
      throw ConfigException(
        'Config file must contain a map at the top level (got ${yaml.runtimeType})',
      );
    }
    return _fromYaml(yaml);
  }

  static ShipnotesConfig _fromYaml(Map root) {
    final s = _Section(root, '');
    final appMap = s.requiredMap('app');
    final versionSourceMap = s.requiredMap('version_source');
    final commitSourceMap = s.requiredMap('commit_source');
    final outputMap = s.requiredMap('output');
    final llmMap = s.requiredMap('llm');
    final pipelineMap = s.requiredMap('pipeline');
    s.ensureNoExtras();

    return ShipnotesConfig(
      app: AppConfig._fromYaml(appMap, 'app'),
      versionSource: VersionSourceConfig._fromYaml(
        versionSourceMap,
        'version_source',
      ),
      commitSource: CommitSourceConfig._fromYaml(
        commitSourceMap,
        'commit_source',
      ),
      output: OutputConfig._fromYaml(outputMap, 'output'),
      llm: LlmConfig._fromYaml(llmMap, 'llm'),
      pipeline: PipelineConfig._fromYaml(pipelineMap, 'pipeline'),
    );
  }
}

/// Internal helper for typed, validated access to a YAML map with
/// strict unknown-key enforcement.
class _Section {
  final Map source;
  final String path;
  final Set<String> _consumed = {};

  _Section(this.source, this.path);

  Object? _get(String key) {
    _consumed.add(key);
    return source[key];
  }

  String requiredString(String key) {
    final v = _get(key);
    if (v == null) {
      throw ConfigException('Missing required field: $key', path: path);
    }
    if (v is! String) {
      throw ConfigException(
        'Field "$key" must be a string (got ${v.runtimeType})',
        path: path,
      );
    }
    return v;
  }

  String? optionalString(String key) {
    final v = _get(key);
    if (v == null) return null;
    if (v is! String) {
      throw ConfigException(
        'Field "$key" must be a string (got ${v.runtimeType})',
        path: path,
      );
    }
    return v;
  }

  String optionalStringWithDefault(String key, String defaultValue) {
    return optionalString(key) ?? defaultValue;
  }

  int optionalIntWithDefault(String key, int defaultValue) {
    final v = _get(key);
    if (v == null) return defaultValue;
    if (v is! int) {
      throw ConfigException(
        'Field "$key" must be an int (got ${v.runtimeType})',
        path: path,
      );
    }
    return v;
  }

  bool optionalBoolWithDefault(String key, bool defaultValue) {
    final v = _get(key);
    if (v == null) return defaultValue;
    if (v is! bool) {
      throw ConfigException(
        'Field "$key" must be a bool (got ${v.runtimeType})',
        path: path,
      );
    }
    return v;
  }

  List<String> requiredStringList(String key) {
    final v = _get(key);
    if (v == null) {
      throw ConfigException('Missing required field: $key', path: path);
    }
    return _asStringList(key, v);
  }

  List<String> optionalStringListWithDefault(
    String key,
    List<String> defaultValue,
  ) {
    final v = _get(key);
    if (v == null) return defaultValue;
    return _asStringList(key, v);
  }

  List<String> _asStringList(String key, Object value) {
    if (value is! List) {
      throw ConfigException(
        'Field "$key" must be a list (got ${value.runtimeType})',
        path: path,
      );
    }
    final result = <String>[];
    for (var i = 0; i < value.length; i++) {
      final item = value[i];
      if (item is! String) {
        throw ConfigException(
          'Field "$key[$i]" must be a string (got ${item.runtimeType})',
          path: path,
        );
      }
      result.add(item);
    }
    return result;
  }

  Map requiredMap(String key) {
    final v = _get(key);
    if (v == null) {
      throw ConfigException('Missing required section: $key', path: path);
    }
    if (v is! Map) {
      throw ConfigException(
        'Section "$key" must be a map (got ${v.runtimeType})',
        path: path,
      );
    }
    return v;
  }

  Map? optionalMap(String key) {
    final v = _get(key);
    if (v == null) return null;
    if (v is! Map) {
      throw ConfigException(
        'Section "$key" must be a map (got ${v.runtimeType})',
        path: path,
      );
    }
    return v;
  }

  void ensureNoExtras() {
    final unknown =
        source.keys
            .where((k) => !_consumed.contains(k.toString()))
            .map((k) => k.toString())
            .toList()
          ..sort();
    if (unknown.isNotEmpty) {
      throw ConfigException(
        'Unknown key(s): ${unknown.join(", ")}',
        path: path,
      );
    }
  }
}
