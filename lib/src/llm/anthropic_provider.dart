import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'llm_provider.dart';

/// Anthropic API implementation of [LLMProvider]. Uses `package:http`
/// directly — no SDK. No retry logic in V1: the pipeline's
/// resumability handles re-runs after transient failures.
class AnthropicProvider implements LLMProvider {
  static const endpoint = 'https://api.anthropic.com/v1/messages';
  static const apiVersion = '2023-06-01';
  static const defaultModel = 'claude-opus-4-7';

  final http.Client _client;
  final String _apiKey;

  /// Constructs an [AnthropicProvider].
  ///
  /// If [apiKey] is non-null it is used directly. Otherwise the
  /// `SHIPNOTES_ANTHROPIC_KEY` variable is read from [environment] (or
  /// [Platform.environment] if [environment] is not provided). Throws
  /// [LLMProviderException] if no API key can be resolved — this
  /// happens at construction time, before any HTTP call.
  AnthropicProvider({
    required http.Client client,
    String? apiKey,
    Map<String, String>? environment,
  })  : _client = client,
        _apiKey = _resolveApiKey(apiKey, environment ?? Platform.environment);

  static String _resolveApiKey(String? explicit, Map<String, String> env) {
    // Future: support reading from OS credential store (keyring_desktop)
    //         and external credential helpers (e.g., `op read`, `pass`).
    //         When added, prefer them over the env var.
    final key = explicit ?? env['SHIPNOTES_ANTHROPIC_KEY'];
    if (key == null || key.isEmpty) {
      throw LLMProviderException(missingKeyMessage);
    }
    return key;
  }

  @override
  Future<String> complete({
    required String prompt,
    required int maxTokens,
    String? model,
  }) async {
    final body = jsonEncode({
      'model': model ?? defaultModel,
      'max_tokens': maxTokens,
      'messages': [
        {'role': 'user', 'content': prompt},
      ],
    });
    final response = await _client.post(
      Uri.parse(endpoint),
      headers: {
        'x-api-key': _apiKey,
        'anthropic-version': apiVersion,
        'content-type': 'application/json',
      },
      body: body,
    );
    if (response.statusCode != 200) {
      throw LLMProviderException(
        'Anthropic API returned HTTP ${response.statusCode}: ${response.body}',
      );
    }
    final decoded = jsonDecode(response.body);
    return _extractText(decoded, response.body);
  }

  static String _extractText(Object? decoded, String rawBody) {
    if (decoded is! Map) {
      throw LLMProviderException(
        'Unexpected response shape (not a JSON object). Raw body: $rawBody',
      );
    }
    final content = decoded['content'];
    if (content is! List || content.isEmpty) {
      throw LLMProviderException(
        'Unexpected response shape (missing or empty "content"). '
        'Raw body: $rawBody',
      );
    }
    final first = content[0];
    if (first is! Map || first['text'] is! String) {
      throw LLMProviderException(
        'Unexpected response shape (missing "content[0].text"). '
        'Raw body: $rawBody',
      );
    }
    return first['text'] as String;
  }
}

class LLMProviderException implements Exception {
  final String message;
  LLMProviderException(this.message);

  @override
  String toString() => 'LLMProviderException: $message';
}

/// Guidance shown when `SHIPNOTES_ANTHROPIC_KEY` is not set. Shared
/// between the provider's construction-time check and the preflight
/// step's env check so both surfaces stay in sync.
const String missingKeyMessage = '''
SHIPNOTES_ANTHROPIC_KEY is not set.

Set it in your environment:
  Windows (cmd):  set SHIPNOTES_ANTHROPIC_KEY=sk-ant-...
  Windows (PS):   \$env:SHIPNOTES_ANTHROPIC_KEY = "sk-ant-..."
  macOS / Linux:  export SHIPNOTES_ANTHROPIC_KEY=sk-ant-...

Get a key from https://console.anthropic.com/settings/keys
Use a key dedicated to shipnotes — do not reuse keys across tools.''';
