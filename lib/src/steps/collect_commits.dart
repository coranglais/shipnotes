import '../sources/commit_source.dart';
import '../sources/git_commit_source.dart';
import 'step.dart';

/// Step 3 — finds the previous release tag, collects every commit
/// since, filters by `skip_prefixes`. Warns but does not fail if zero
/// commits survive filtering.
class CollectCommitsStep implements Step {
  final CommitSource? _explicitSource;

  CollectCommitsStep({CommitSource? commitSource})
      : _explicitSource = commitSource;

  @override
  String get name => 'collect_commits';

  @override
  int get number => 3;

  @override
  Map<String, Object?> inputsFor(StepContext context) => {
        'source_type': context.config.commitSource.type,
        'skip_prefixes':
            List<String>.from(context.config.commitSource.skipPrefixes)..sort(),
      };

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final source = _sourceFor(context);
    final lastTag = await source.lastReleaseTag();
    if (lastTag == null) {
      context.logger.info(
        '  No prior release tag found — including all commits.',
      );
    } else {
      context.logger.info('  Last release tag: $lastTag');
    }
    final allCommits = await source.commitsSince(lastTag);
    final skip = context.config.commitSource.skipPrefixes.toSet();
    final filtered = allCommits
        .where((c) => c.type == null || !skip.contains(c.type))
        .toList();
    context.logger.info(
      '  ${filtered.length} commit(s) after filtering '
      '(${allCommits.length} total).',
    );
    if (filtered.isEmpty) {
      context.logger.warn(
        'No commits remaining after applying skip_prefixes. '
        'Release notes will be empty.',
      );
    }
    return {
      'previous_tag': lastTag,
      'commits': filtered.map(_toJson).toList(),
      'count': filtered.length,
    };
  }

  static Map<String, dynamic> _toJson(Commit c) => {
        'sha': c.sha,
        'subject': c.subject,
        'body': c.body,
        'date': c.date.toIso8601String(),
        'type': c.type,
      };

  CommitSource _sourceFor(StepContext context) {
    if (_explicitSource != null) return _explicitSource;
    final cfg = context.config.commitSource;
    switch (cfg.type) {
      case 'git':
        return GitCommitSource(
          workingDirectory: context.workingDirectory,
          logger: context.logger,
        );
      default:
        throw UnsupportedError(
          'Unknown commit source type: ${cfg.type}. V1 supports: git.',
        );
    }
  }
}
