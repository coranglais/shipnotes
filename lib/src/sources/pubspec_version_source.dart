import 'dart:io';

import 'version_source.dart';

/// Pubspec implementation of [VersionSource]. Uses regex replacement
/// so comments and formatting around the version line are preserved
/// — does not round-trip the YAML.
class PubspecVersionSource implements VersionSource {
  /// Path to the target repo's `pubspec.yaml`.
  final String pubspecPath;

  PubspecVersionSource({required this.pubspecPath});

  /// Matches the version line: `version: X.Y.Z` with optional `+N`.
  /// Groups: (1) `version:` + whitespace prefix, (2) major, (3) minor,
  /// (4) patch, (5) build (nullable), (6) trailing whitespace.
  static final _versionLinePattern = RegExp(
    r'^(version:\s*)(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?([ \t]*\r?)$',
    multiLine: true,
  );

  /// Matches a standalone semver string (for parsing arbitrary version
  /// values outside the pubspec context).
  static final _semverPattern = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$',
  );

  @override
  Future<String> currentVersion() async {
    final content = await File(pubspecPath).readAsString();
    final match = _versionLinePattern.firstMatch(content);
    if (match == null) {
      throw VersionSourceException(
        'No version line found in $pubspecPath. '
        'Expected "version: X.Y.Z" or "version: X.Y.Z+N".',
      );
    }
    return _formatVersion(
      match.group(2)!,
      match.group(3)!,
      match.group(4)!,
      match.group(5),
    );
  }

  @override
  Future<void> writeVersion(String newVersion) async {
    final file = File(pubspecPath);
    final content = await file.readAsString();
    final replaced = content.replaceFirstMapped(_versionLinePattern, (m) {
      return '${m.group(1)}$newVersion${m.group(6)}';
    });
    if (replaced == content) {
      throw VersionSourceException(
        'Failed to write version — no version line matched in $pubspecPath.',
      );
    }
    await file.writeAsString(replaced);
  }

  @override
  Future<String> nextVersion(VersionBump bump) async {
    final current = await currentVersion();
    return _computeNext(current, bump);
  }

  @override
  Future<String> bumpVersion(VersionBump bump) async {
    final next = await nextVersion(bump);
    await writeVersion(next);
    return next;
  }

  static String _computeNext(String current, VersionBump bump) {
    final match = _semverPattern.firstMatch(current);
    if (match == null) {
      throw VersionSourceException(
        'Current version "$current" is not a valid X.Y.Z or X.Y.Z+N string.',
      );
    }
    var major = int.parse(match.group(1)!);
    var minor = int.parse(match.group(2)!);
    var patch = int.parse(match.group(3)!);
    final buildStr = match.group(4);

    switch (bump) {
      case VersionBump.major:
        major += 1;
        minor = 0;
        patch = 0;
      case VersionBump.minor:
        minor += 1;
        patch = 0;
      case VersionBump.patch:
        patch += 1;
    }

    final newBuild =
        buildStr == null ? null : (int.parse(buildStr) + 1).toString();
    return _formatVersion('$major', '$minor', '$patch', newBuild);
  }

  static String _formatVersion(
    String major,
    String minor,
    String patch,
    String? build,
  ) {
    if (build == null) return '$major.$minor.$patch';
    return '$major.$minor.$patch+$build';
  }
}

class VersionSourceException implements Exception {
  final String message;
  VersionSourceException(this.message);

  @override
  String toString() => 'VersionSourceException: $message';
}
