/// Extension seam for the "what changed" source. V1 ships
/// `GitCommitSource`; future sources could include the GitHub API,
/// Jira, or conventional-commits parsers.
abstract class CommitSource {
  /// Returns commits reachable from HEAD but not from [ref]. If [ref]
  /// is `null`, returns all commits reachable from HEAD.
  Future<List<Commit>> commitsSince(String? ref);

  /// Returns the most recent tag matching [pattern], or `null` if no
  /// tag matches. Default pattern matches semver-style release tags.
  Future<String?> lastReleaseTag({String pattern = r'^v\d+\.\d+\.\d+$'});
}

/// A single commit. [type] is the conventional-commit prefix (e.g.,
/// `feat`, `fix`) or `null` if the subject doesn't start with one.
class Commit {
  final String sha;
  final String subject;
  final String? body;
  final DateTime date;

  const Commit({
    required this.sha,
    required this.subject,
    required this.date,
    this.body,
  });

  static final _typePattern = RegExp(r'^([a-z]+)(?:\([^)]*\))?!?:');

  /// Conventional commit type parsed from the subject prefix.
  /// Matches `type:`, `type(scope):`, `type!:`, `type(scope)!:`.
  /// Returns `null` if the subject doesn't start with a lowercase
  /// alphabetic prefix followed by one of those separators.
  String? get type => _typePattern.firstMatch(subject)?.group(1);
}
