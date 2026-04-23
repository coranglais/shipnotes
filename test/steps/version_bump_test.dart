import 'package:shipnotes/src/config.dart';
import 'package:shipnotes/src/logger.dart';
import 'package:shipnotes/src/sources/version_source.dart';
import 'package:shipnotes/src/steps/step.dart';
import 'package:shipnotes/src/steps/version_bump.dart';
import 'package:test/test.dart';

class _FakeVersionSource implements VersionSource {
  String current;
  VersionBump? lastBump;

  _FakeVersionSource(this.current);

  @override
  Future<String> currentVersion() async => current;

  @override
  Future<void> writeVersion(String newVersion) async {
    current = newVersion;
  }

  @override
  Future<String> bumpVersion(VersionBump bump) async {
    lastBump = bump;
    final parts = current.split('+');
    final semver = parts[0].split('.').map(int.parse).toList();
    switch (bump) {
      case VersionBump.major:
        current = '${semver[0] + 1}.0.0';
      case VersionBump.minor:
        current = '${semver[0]}.${semver[1] + 1}.0';
      case VersionBump.patch:
        current = '${semver[0]}.${semver[1]}.${semver[2] + 1}';
    }
    if (parts.length == 2) {
      current = '$current+${int.parse(parts[1]) + 1}';
    }
    return current;
  }
}

ShipnotesConfig _config() => const ShipnotesConfig(
      app: AppConfig(name: 'T', description: 'T', audience: 'T'),
      versionSource: VersionSourceConfig(type: 'pubspec', path: 'pubspec.yaml'),
      commitSource: CommitSourceConfig(
        type: 'git',
        skipPrefixes: [],
        includeBody: false,
      ),
      output: OutputConfig(
        formatter: 'play_store',
        maxCharsPerLocale: 500,
        directory: 'release_notes/',
        filenamePattern: '{locale}.txt',
        locales: ['en'],
      ),
      llm: LlmConfig(
        provider: 'anthropic',
        model: 'claude-opus-4-7',
        maxTokens: 2000,
      ),
      pipeline: PipelineConfig(
        requireCleanGit: true,
        requireMainBranch: true,
        runDartAnalyze: true,
        runDartFormatCheck: true,
        runTests: true,
        runArbConsistencyCheck: true,
        arbDirectory: null,
        arbTemplate: null,
        buildCommand: 'echo',
        buildOutput: 'out',
        upload: UploadConfig(enabled: false),
      ),
    );

StepContext _ctx({
  required VersionBump bump,
  required String workingDirectory,
}) =>
    StepContext(
      config: _config(),
      logger: Logger(level: LogLevel.error),
      previousOutputs: const {},
      options: StepOptions(versionBump: bump),
      workingDirectory: workingDirectory,
    );

void main() {
  group('VersionBumpStep', () {
    test('patch bump outputs previous and new version', () async {
      final source = _FakeVersionSource('1.2.3+45');
      final step = VersionBumpStep(versionSource: source);
      final out = await step.run(
        _ctx(bump: VersionBump.patch, workingDirectory: '/tmp'),
      );
      expect(out['previous_version'], '1.2.3+45');
      expect(out['new_version'], '1.2.4+46');
      expect(source.lastBump, VersionBump.patch);
    });

    test('minor bump resets patch and increments build', () async {
      final source = _FakeVersionSource('1.2.3+45');
      final step = VersionBumpStep(versionSource: source);
      final out = await step.run(
        _ctx(bump: VersionBump.minor, workingDirectory: '/tmp'),
      );
      expect(out['new_version'], '1.3.0+46');
    });

    test('major bump resets minor and patch', () async {
      final source = _FakeVersionSource('1.2.3+45');
      final step = VersionBumpStep(versionSource: source);
      final out = await step.run(
        _ctx(bump: VersionBump.major, workingDirectory: '/tmp'),
      );
      expect(out['new_version'], '2.0.0+46');
    });
  });
}
