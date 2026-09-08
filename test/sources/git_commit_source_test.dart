import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/sources/git_commit_source.dart';
import 'package:test/test.dart';

Future<void> _run(String cwd, String cmd, List<String> args) async {
  final result = await Process.run(cmd, args, workingDirectory: cwd);
  if (result.exitCode != 0) {
    throw StateError(
      'Command failed: $cmd ${args.join(" ")}\n${result.stderr}',
    );
  }
}

void main() {
  group('GitCommitSource', () {
    late Directory tempDir;
    late GitCommitSource source;
    late File dummyFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_git_test_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      await _run(tempDir.path, 'git', ['init', '-q', '-b', 'main']);
      await _run(tempDir.path, 'git', [
        'config',
        'user.email',
        'test@example.com',
      ]);
      await _run(tempDir.path, 'git', ['config', 'user.name', 'Test']);
      await _run(tempDir.path, 'git', [
        'config',
        'commit.gpgsign',
        'false',
      ]);
      dummyFile = File(p.join(tempDir.path, 'dummy.txt'));
      source = GitCommitSource(workingDirectory: tempDir.path);
    });

    Future<void> addCommit(String subject) async {
      await dummyFile.writeAsString(
        '${DateTime.now().microsecondsSinceEpoch}\n',
      );
      await _run(tempDir.path, 'git', ['add', 'dummy.txt']);
      await _run(tempDir.path, 'git', ['commit', '-q', '-m', subject]);
    }

    Future<void> addTag(String tag) async {
      await _run(tempDir.path, 'git', ['tag', tag]);
    }

    test('commitsSince returns all commits when ref is null', () async {
      await addCommit('feat: first');
      await addCommit('fix: second');
      await addCommit('docs: third');
      final commits = await source.commitsSince(null);
      expect(commits.length, 3);
      // git log default order is newest-first
      expect(commits[0].subject, 'docs: third');
      expect(commits[1].subject, 'fix: second');
      expect(commits[2].subject, 'feat: first');
    });

    test('commitsSince since a ref returns only commits after it', () async {
      await addCommit('feat: first');
      await addTag('v1.0.0');
      await addCommit('fix: second');
      await addCommit('feat: third');
      final commits = await source.commitsSince('v1.0.0');
      expect(commits.length, 2);
      expect(commits.map((c) => c.subject), ['feat: third', 'fix: second']);
    });

    test('lastReleaseTag returns most recent matching tag', () async {
      await addCommit('feat: first');
      await addTag('v1.0.0');
      await addCommit('feat: second');
      await addTag('v1.0.1');
      await addCommit('feat: third');
      await addTag('v1.1.0');
      final tag = await source.lastReleaseTag();
      expect(tag, 'v1.1.0');
    });

    test(
      'lastReleaseTag matches the +N shape CommitAndTagStep writes and '
      'sorts it above older bare and +N tags',
      () async {
        // Regression: the default pattern used to anchor at the patch
        // number, so a tag written by shipnotes itself (v{version} with
        // the pubspec build number) was never matched and every release
        // after the first fell back to full-history notes.
        await addCommit('feat: first');
        await addTag('v1.0.0');
        await addCommit('feat: second');
        await addTag('v1.0.0+3');
        await addCommit('feat: third');
        await addTag('v1.0.1+3');
        await addCommit('feat: fourth');
        await addTag('v1.0.1+4');
        final tag = await source.lastReleaseTag();
        expect(tag, 'v1.0.1+4');
        final commits = await source.commitsSince(tag);
        expect(commits, isEmpty);
      },
    );

    test('lastReleaseTag returns null when no tags match', () async {
      await addCommit('feat: first');
      // No tags at all.
      final tag = await source.lastReleaseTag();
      expect(tag, isNull);
    });

    test(
      'lastReleaseTag skips non-matching tags and returns the matching one',
      () async {
        await addCommit('feat: first');
        await addTag('alpha');
        await addTag('release-2024-01');
        await addTag('v0.9.0');
        final tag = await source.lastReleaseTag();
        expect(tag, 'v0.9.0');
      },
    );

    test('commit subject with special characters round-trips', () async {
      const tricky = r'feat: special "quotes" & symbols \backslash';
      await addCommit(tricky);
      final commits = await source.commitsSince(null);
      expect(commits.length, 1);
      expect(commits[0].subject, tricky);
    });

    test('Commit.type parses conventional prefixes correctly', () async {
      await addCommit('feat: thing');
      await addCommit('fix(scope): bug');
      await addCommit('feat!: breaking');
      await addCommit('no prefix here');
      final commits = await source.commitsSince(null);
      // newest-first
      expect(commits[0].type, isNull);
      expect(commits[1].type, 'feat');
      expect(commits[2].type, 'fix');
      expect(commits[3].type, 'feat');
    });
  });
}
