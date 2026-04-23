/// Extension seam for the "where is the version" source. V1 ships
/// `PubspecVersionSource`; future sources could target `package.json`,
/// `Cargo.toml`, or standalone version files.
abstract class VersionSource {
  Future<String> currentVersion();
  Future<void> writeVersion(String newVersion);
  Future<String> bumpVersion(VersionBump bump);
}

/// Semver bump axis.
enum VersionBump { major, minor, patch }
