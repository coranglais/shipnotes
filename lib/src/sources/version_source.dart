/// Extension seam for the "where is the version" source. V1 ships
/// `PubspecVersionSource`; future sources could target `package.json`,
/// `Cargo.toml`, or standalone version files.
abstract class VersionSource {
  /// Reads the current version string from the source.
  Future<String> currentVersion();

  /// Computes the version that would result from applying [bump]
  /// without writing it. Pair with [writeVersion] when the compute and
  /// write should happen at different points — the pipeline computes
  /// early (step 2, before the human review pause) and writes late
  /// (step 6, atomically with the release commit) so a dry-run or an
  /// aborted review never mutates the version file on disk.
  Future<String> nextVersion(VersionBump bump);

  /// Writes [newVersion] back to the source. No semver math.
  Future<void> writeVersion(String newVersion);

  /// Computes the next version per [bump] and writes it in one step.
  ///
  /// Deprecated in favour of [nextVersion] + [writeVersion]. The
  /// shipnotes pipeline relies on compute-early / write-late to keep
  /// dry-runs and aborted reviews from leaving `pubspec.yaml` in a
  /// mutated-but-uncommitted state — see DESIGN.md §The release
  /// pipeline. Kept for backwards compatibility; will be removed in V2.
  @Deprecated(
    'Use nextVersion + writeVersion separately. shipnotes computes the '
    'next version at step 2 but writes only at step 6 so dry-runs and '
    'aborted reviews never mutate the version file.',
  )
  Future<String> bumpVersion(VersionBump bump);
}

/// Semver bump axis.
enum VersionBump { major, minor, patch }
