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

  /// Writes one file per locale in [localeToNotes], using
  /// [config.directory] (with `{version}` interpolated) and
  /// [config.filenamePattern] (with `{locale}` interpolated).
  /// Returns the list of [File] objects written.
  Future<List<File>> write({
    required Map<String, String> localeToNotes,
    required String version,
    required OutputConfig config,
  });
}
