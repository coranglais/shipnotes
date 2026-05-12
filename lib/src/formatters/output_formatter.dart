import 'dart:io';

import '../config.dart';

/// Extension seam for how locale-keyed release notes are written to
/// disk. V1 ships [PlayStoreFormatter]; future formatters could
/// target App Store Connect, GitHub Releases, or keepachangelog.
abstract class OutputFormatter {
  /// Per-locale character budget enforced by [write]. Different
  /// destinations have radically different limits — Play Store 500,
  /// App Store Connect 4000, GitHub Releases effectively unlimited —
  /// so this is a formatter concern, not a global config concern. The
  /// LLM is told the limit from here, not from [OutputConfig].
  int get maxCharsPerLocale;

  /// Soft target the LLM aims for, leaving headroom below
  /// [maxCharsPerLocale]. The target gives the model room to maneuver;
  /// the max is the contract. Default is 85% of [maxCharsPerLocale];
  /// formatters can override if their destination tolerates more or
  /// less headroom.
  int get targetCharsPerLocale => (maxCharsPerLocale * 0.85).round();

  /// Writes one file per locale in [localeToNotes], using
  /// [config.directory] (with `{version}` interpolated) and
  /// [config.filenamePattern] (with `{locale}` interpolated).
  /// Returns the list of [File] objects written.
  ///
  /// If [allowOverLimit] is false (the default), any locale exceeding
  /// [maxCharsPerLocale] throws before any file is written. If true,
  /// over-limit locales are written anyway — used by the pipeline's
  /// soft fall-through after LLM retries fail to converge, so the
  /// human-review step can surface the over-budget content to the
  /// user. The hard safety check then runs in `HumanReviewStep`.
  Future<List<File>> write({
    required Map<String, String> localeToNotes,
    required String version,
    required OutputConfig config,
    bool allowOverLimit = false,
  });
}
