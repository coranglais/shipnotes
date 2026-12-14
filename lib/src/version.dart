import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:yaml/yaml.dart';

/// Reads the shipnotes package version from `pubspec.yaml` at runtime.
///
/// Resolves the `shipnotes` package URI via [Isolate.resolvePackageUri]
/// to find `lib/`, then walks up one level to find `pubspec.yaml`.
/// This works under `dart run` and `dart test`; under `dart compile
/// exe` (not a V1 target — see PROGRESS.md follow-up work) the URI
/// resolution returns `null` and this falls back to `'unknown'` rather
/// than crashing.
Future<String> readShipnotesVersion() async {
  try {
    final libUri = await Isolate.resolvePackageUri(
      Uri.parse('package:shipnotes/shipnotes.dart'),
    );
    if (libUri == null) return 'unknown';
    final pubspecUri = File.fromUri(
      libUri,
    ).parent.parent.uri.resolve('pubspec.yaml');
    final content = await File.fromUri(pubspecUri).readAsString();
    final yaml = loadYaml(content);
    if (yaml is! Map) return 'unknown';
    final version = yaml['version'];
    return version?.toString() ?? 'unknown';
  } catch (_) {
    return 'unknown';
  }
}
