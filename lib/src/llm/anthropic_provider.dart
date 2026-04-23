/// Anthropic API implementation of `LLMProvider`. Uses `package:http`
/// directly (no SDK). API key read from `ANTHROPIC_API_KEY`. No retry
/// logic — pipeline resumability handles re-runs.
library;
