import 'dart:io';
import 'dart:isolate';

/// A plain-text prompt template with `{{variable}}` placeholders.
///
/// Variable names match `[a-zA-Z_][a-zA-Z0-9_]*`. Calling [render]
/// with a map missing any variable referenced by the template throws
/// [PromptTemplateException] — this is deliberate; we never ship a
/// prompt with unfilled placeholders to the LLM. Extra entries in the
/// map are silently ignored.
class PromptTemplate {
  PromptTemplate(this.raw);

  final String raw;

  static final _placeholderPattern = RegExp(
    r'\{\{([a-zA-Z_][a-zA-Z0-9_]*)\}\}',
  );

  /// Interpolates every `{{name}}` placeholder. Throws
  /// [PromptTemplateException] if the template references a variable
  /// not present in [values].
  String render(Map<String, String> values) {
    final missing = <String>{};
    final rendered = raw.replaceAllMapped(_placeholderPattern, (match) {
      final name = match.group(1)!;
      final value = values[name];
      if (value == null) {
        missing.add(name);
        return match.group(0)!;
      }
      return value;
    });
    if (missing.isNotEmpty) {
      final sorted = missing.toList()..sort();
      throw PromptTemplateException(
        'Template has unresolved variable(s): ${sorted.join(", ")}',
      );
    }
    return rendered;
  }

  /// Loads a prompt asset under the shipnotes package. [packageRelativePath]
  /// is the path from the shipnotes package root, e.g.
  /// `lib/src/llm/prompts/release_notes.prompt`.
  ///
  /// V1 targets `dart run` invocation; AOT-compiled distribution will
  /// need a different asset-loading strategy (see PROGRESS.md
  /// Follow-up).
  static Future<PromptTemplate> loadFromAsset(
    String packageRelativePath,
  ) async {
    final resolved = await _resolveAsset(packageRelativePath);
    final content = await File(resolved).readAsString();
    return PromptTemplate(content);
  }

  static Future<String> _resolveAsset(String packageRelativePath) async {
    if (!packageRelativePath.startsWith('lib/')) {
      throw PromptTemplateException(
        'Expected path starting with "lib/", got: $packageRelativePath',
      );
    }
    final libRelative = packageRelativePath.substring('lib/'.length);
    final packageUri = Uri.parse('package:shipnotes/$libRelative');
    final resolved = await Isolate.resolvePackageUri(packageUri);
    if (resolved == null) {
      throw PromptTemplateException(
        'Could not resolve package URI: $packageUri. '
        'Is the shipnotes package visible in package_config.json?',
      );
    }
    return resolved.toFilePath();
  }
}

class PromptTemplateException implements Exception {
  final String message;
  PromptTemplateException(this.message);

  @override
  String toString() => 'PromptTemplateException: $message';
}
