import 'package:path/path.dart' as p;

import '../sources/pubspec_version_source.dart';
import '../sources/version_source.dart';
import 'step.dart';

/// Step 2 — reads the current version, applies the bump requested via
/// [StepOptions.versionBump], writes it back. Does **not** commit —
/// commit happens in step 6.
class VersionBumpStep implements Step {
  /// Optional override; when null a [VersionSource] is constructed from
  /// `config.versionSource` at run time.
  final VersionSource? _explicitSource;

  VersionBumpStep({VersionSource? versionSource})
      : _explicitSource = versionSource;

  @override
  String get name => 'version_bump';

  @override
  int get number => 2;

  @override
  Map<String, Object?> inputsFor(StepContext context) => {
        'bump': context.options.versionBump.name,
        'source_type': context.config.versionSource.type,
        'source_path': context.config.versionSource.path,
      };

  @override
  Future<Map<String, dynamic>> run(StepContext context) async {
    final source = _sourceFor(context);
    final previous = await source.currentVersion();
    final next = await source.bumpVersion(context.options.versionBump);
    context.logger.info('  $previous → $next');
    return {'previous_version': previous, 'new_version': next};
  }

  VersionSource _sourceFor(StepContext context) {
    if (_explicitSource != null) return _explicitSource;
    final cfg = context.config.versionSource;
    switch (cfg.type) {
      case 'pubspec':
        return PubspecVersionSource(
          pubspecPath: p.join(context.workingDirectory, cfg.path),
        );
      default:
        throw UnsupportedError(
          'Unknown version source type: ${cfg.type}. '
          'V1 supports: pubspec.',
        );
    }
  }
}
