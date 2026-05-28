/// ISO locale codes mapped to their human-readable language names.
///
/// Shared between [OutputConfig] (which validates configured locales
/// at load time, so a misconfigured user discovers the error before
/// preflight has had a chance to run) and `GenerateNotesStep` (which
/// renders the human names into the LLM prompt). Both layers read
/// from this single constant so adding a locale is a one-edit change.
///
/// To add a new locale: add an entry below and run `dart test`. The
/// loader picks it up automatically; no other changes needed for the
/// config or prompt paths.
const localeNames = <String, String>{
  'en': 'English',
  'es': 'Spanish',
  'fr': 'French',
  'ca': 'Catalan',
  'ru': 'Russian',
  'cs': 'Czech',
};
