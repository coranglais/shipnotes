import 'dart:io';

import 'package:path/path.dart' as p;

import '../config.dart';
import 'output_formatter.dart';

/// Play Store implementation of [OutputFormatter]. Writes one file per
/// locale to `release_notes/v{version}/{locale}.txt` (by default),
/// validating per-locale character budget first so no files are
/// written if any locale is over-budget.
class PlayStoreFormatter extends OutputFormatter {
  /// Directory against which `config.directory` is resolved when it's
  /// a relative path. Defaults to the current working directory.
  final String baseDirectory;

  PlayStoreFormatter({String? baseDirectory})
      : baseDirectory = baseDirectory ?? Directory.current.path;

  /// Google Play Store's per-locale release-notes limit is 500
  /// characters. It's a policy constant, not a configurable knob.
  @override
  int get maxCharsPerLocale => 500;

  @override
  Future<List<File>> write({
    required Map<String, String> localeToNotes,
    required String version,
    required OutputConfig config,
    bool allowOverLimit = false,
  }) async {
    if (!allowOverLimit) {
      for (final entry in localeToNotes.entries) {
        final length = entry.value.length;
        if (length > maxCharsPerLocale) {
          throw OutputFormatterException(
            'Release notes for locale "${entry.key}" are $length '
            'characters; max is $maxCharsPerLocale.',
          );
        }
      }
    }

    final interpolatedDir = config.directory.replaceAll('{version}', version);
    final dirPath = p.join(baseDirectory, interpolatedDir);
    await Directory(dirPath).create(recursive: true);

    final files = <File>[];
    for (final entry in localeToNotes.entries) {
      final filename = config.filenamePattern.replaceAll(
        '{locale}',
        entry.key,
      );
      final file = File(p.join(dirPath, filename));
      await file.writeAsString(entry.value);
      files.add(file);
    }
    return files;
  }
}

class OutputFormatterException implements Exception {
  final String message;
  OutputFormatterException(this.message);

  @override
  String toString() => 'OutputFormatterException: $message';
}
