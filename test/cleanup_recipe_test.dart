import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/cleanup_recipe.dart';
import 'package:test/test.dart';

/// Writes a state file under `<workingDirectory>/.shipnotes/state/`
/// with the given filename and outputs map. Mirrors `StateStore.write`'s
/// on-disk shape (`{step, ran_at, inputs_hash, outputs}`) just enough
/// for the helper to read what it needs.
Future<void> _writeState(
  String workingDirectory,
  String filename,
  String stepName,
  Map<String, Object?> outputs,
) async {
  final stateDir = Directory(
    p.join(workingDirectory, '.shipnotes', 'state'),
  );
  await stateDir.create(recursive: true);
  final file = File(p.join(stateDir.path, filename));
  await file.writeAsString(
    jsonEncode({
      'step': stepName,
      'ran_at': DateTime.now().toIso8601String(),
      'inputs_hash': 'x',
      'outputs': outputs,
    }),
  );
}

void main() {
  group('buildPartingMessage', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_parting_');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });
    });

    test(
      'no .shipnotes/state — no artifacts, no cleanup commands',
      () async {
        final m = buildPartingMessage(
          workingDirectory: tempDir.path,
          exitContext: 'Pipeline failed at preflight.',
        );
        expect(m.hasArtifacts, isFalse);
        expect(m.artifacts, isEmpty);
        expect(m.cleanupCommands, isEmpty);
        expect(m.exitContext, 'Pipeline failed at preflight.');
        expect(m.render(), 'Pipeline failed at preflight.');
      },
    );

    test('version-bump-only — pubspec in artifacts and cleanup', () async {
      await _writeState(
        tempDir.path,
        '02_version_bump.json',
        'version_bump',
        {'previous_version': '0.1.1+2', 'new_version': '0.1.2+3'},
      );

      final m = buildPartingMessage(
        workingDirectory: tempDir.path,
        exitContext: 'Pipeline aborted.',
      );
      expect(m.hasArtifacts, isTrue);
      expect(
        m.artifacts.single,
        equals('pubspec.yaml (bumped 0.1.1+2 → 0.1.2+3)'),
      );
      expect(m.cleanupCommands, contains('git checkout -- pubspec.yaml'));
      expect(m.cleanupCommands, contains('rm -rf .shipnotes/state/'));
      // No release_notes artifact or rm because generate_notes never ran.
      expect(
        m.cleanupCommands.any((c) => c.contains('release_notes')),
        isFalse,
      );
    });

    test(
      'version-bump + generate-notes — both artifacts and recipe lines',
      () async {
        await _writeState(
          tempDir.path,
          '02_version_bump.json',
          'version_bump',
          {'previous_version': '0.1.1+2', 'new_version': '0.1.2+3'},
        );
        final notesDir = Directory(
          p.join(tempDir.path, 'release_notes', 'v0.1.2+3'),
        );
        await notesDir.create(recursive: true);
        final enPath = p.join(notesDir.path, 'en.txt');
        final esPath = p.join(notesDir.path, 'es.txt');
        await File(enPath).writeAsString('en notes');
        await File(esPath).writeAsString('es notes');
        await _writeState(
          tempDir.path,
          '04_generate_notes.json',
          'generate_notes',
          {
            'files_written': [enPath, esPath],
            'locale_count': 2,
          },
        );

        final m = buildPartingMessage(
          workingDirectory: tempDir.path,
          exitContext: 'Dry run complete. No commits made.',
        );
        expect(m.hasArtifacts, isTrue);
        expect(
          m.artifacts,
          containsAll([
            'pubspec.yaml (bumped 0.1.1+2 → 0.1.2+3)',
            // Path is shown relative to workingDirectory.
            anyOf(
              equals('release_notes/v0.1.2+3/en.txt'),
              equals('release_notes\\v0.1.2+3\\en.txt'),
            ),
            anyOf(
              equals('release_notes/v0.1.2+3/es.txt'),
              equals('release_notes\\v0.1.2+3\\es.txt'),
            ),
          ]),
        );
        expect(m.cleanupCommands, contains('git checkout -- pubspec.yaml'));
        // Recipe uses forward slashes for cross-shell readability and
        // targets the version-specific subdirectory, never the
        // top-level release_notes/.
        expect(m.cleanupCommands, contains('rm -rf release_notes/v0.1.2+3'));
        expect(
          m.cleanupCommands,
          isNot(contains('rm -rf release_notes/')),
        );
        expect(m.cleanupCommands, contains('rm -rf .shipnotes/state/'));
      },
    );

    test(
      'recipe targets only the current version directory, not prior ones',
      () async {
        // Simulate the user having a previously-shipped
        // release_notes/v0.1.0+1/ directory already committed to the
        // repo. The current run bumped to 0.1.2+3 and wrote files into
        // a new directory; the cleanup must NOT touch v0.1.0+1.
        final priorDir = Directory(
          p.join(tempDir.path, 'release_notes', 'v0.1.0+1'),
        );
        await priorDir.create(recursive: true);
        await File(p.join(priorDir.path, 'en.txt'))
            .writeAsString('prior shipped notes');

        final currentDir = Directory(
          p.join(tempDir.path, 'release_notes', 'v0.1.2+3'),
        );
        await currentDir.create(recursive: true);
        final currentEn = p.join(currentDir.path, 'en.txt');
        await File(currentEn).writeAsString('current notes');

        await _writeState(
          tempDir.path,
          '02_version_bump.json',
          'version_bump',
          {'previous_version': '0.1.1+2', 'new_version': '0.1.2+3'},
        );
        await _writeState(
          tempDir.path,
          '04_generate_notes.json',
          'generate_notes',
          {
            'files_written': [currentEn],
            'locale_count': 1,
          },
        );

        final m = buildPartingMessage(
          workingDirectory: tempDir.path,
          exitContext: 'Dry run complete.',
        );
        // Recipe targets v0.1.2+3, not v0.1.0+1, and not release_notes/
        // wholesale.
        expect(m.cleanupCommands, contains('rm -rf release_notes/v0.1.2+3'));
        expect(
          m.cleanupCommands.any((c) => c.contains('v0.1.0+1')),
          isFalse,
        );
        expect(
          m.cleanupCommands.any((c) => c == 'rm -rf release_notes/'),
          isFalse,
        );
      },
    );

    test(
      'real commit_and_tag — artifacts are committed, not surfaced',
      () async {
        // Step 6 ran as a real commit (not dry_run). Even though
        // earlier steps wrote pubspec/release_notes, those are now
        // committed to git — they're not "leftovers" anymore.
        await _writeState(
          tempDir.path,
          '02_version_bump.json',
          'version_bump',
          {'previous_version': '0.1.1+2', 'new_version': '0.1.2+3'},
        );
        await _writeState(
          tempDir.path,
          '04_generate_notes.json',
          'generate_notes',
          {
            'files_written': ['/tmp/release_notes/v0.1.2+3/en.txt'],
            'locale_count': 1,
          },
        );
        await _writeState(
          tempDir.path,
          '06_commit_and_tag.json',
          'commit_and_tag',
          {
            'tag': 'v0.1.2+3',
            'commit_sha': 'abc123',
            'dry_run': false,
          },
        );

        final m = buildPartingMessage(
          workingDirectory: tempDir.path,
          exitContext: 'Pipeline failed at build.',
        );
        expect(m.hasArtifacts, isFalse);
        expect(m.cleanupCommands, isEmpty);
        // The exit context still appears so the user knows why we
        // stopped, even though nothing needs cleaning.
        expect(m.render(), 'Pipeline failed at build.');
      },
    );

    test('dry-run commit_and_tag — artifacts still surfaced', () async {
      // Step 6 ran but in dry-run mode (no real commit). The
      // artifacts ARE leftovers and should be in the cleanup recipe.
      await _writeState(
        tempDir.path,
        '02_version_bump.json',
        'version_bump',
        {'previous_version': '0.1.1+2', 'new_version': '0.1.2+3'},
      );
      await _writeState(
        tempDir.path,
        '06_commit_and_tag.json',
        'commit_and_tag',
        {'tag': 'v0.1.2+3', 'commit_sha': null, 'dry_run': true},
      );

      final m = buildPartingMessage(
        workingDirectory: tempDir.path,
        exitContext: 'Dry run complete. No commits made.',
      );
      expect(m.hasArtifacts, isTrue);
      expect(
        m.artifacts.single,
        contains('pubspec.yaml'),
      );
    });

    test('rendered output is shaped correctly', () async {
      await _writeState(
        tempDir.path,
        '02_version_bump.json',
        'version_bump',
        {'previous_version': '0.1.1+2', 'new_version': '0.1.2+3'},
      );
      final m = buildPartingMessage(
        workingDirectory: tempDir.path,
        exitContext: 'Dry run complete. No commits made.',
      );
      final out = m.render();
      expect(out, startsWith('Dry run complete.'));
      expect(out, contains('Files written but not committed:'));
      expect(
        out,
        contains('To resume: re-run shipnotes'),
      );
      expect(out, contains('To discard and start fresh:'));
      expect(out, contains('git checkout -- pubspec.yaml'));
    });
  });
}
