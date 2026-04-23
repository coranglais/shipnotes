/// Extension seam for LLM backends. V1 ships [AnthropicProvider].
/// Future providers (OpenAI, Gemini, local models) implement this
/// interface additively.
abstract class LLMProvider {
  /// Sends a single user message and returns the full text response.
  Future<String> complete({
    required String prompt,
    required int maxTokens,
    String? model,
  });
}
