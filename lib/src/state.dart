import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Persisted record of a step's completed run.
class StepState {
  final String step;
  final DateTime ranAt;
  final String inputsHash;
  final Map<String, dynamic> outputs;

  const StepState({
    required this.step,
    required this.ranAt,
    required this.inputsHash,
    required this.outputs,
  });

  Map<String, dynamic> toJson() => {
        'step': step,
        'ran_at': ranAt.toIso8601String(),
        'inputs_hash': inputsHash,
        'outputs': outputs,
      };

  factory StepState.fromJson(Map<String, dynamic> json) => StepState(
        step: json['step'] as String,
        ranAt: DateTime.parse(json['ran_at'] as String),
        inputsHash: json['inputs_hash'] as String,
        outputs: (json['outputs'] as Map).cast<String, dynamic>(),
      );
}

/// Reads, writes, and clears per-step state under
/// `<workingDirectory>/.shipnotes/state/`.
class StateStore {
  /// The target repo root. State lives under `.shipnotes/state/`
  /// inside this directory.
  final String workingDirectory;

  StateStore({required this.workingDirectory});

  String get stateDir => p.join(workingDirectory, '.shipnotes', 'state');

  String fileName(int number, String name) =>
      '${number.toString().padLeft(2, '0')}_$name.json';

  String _filePath(int number, String name) =>
      p.join(stateDir, fileName(number, name));

  /// Returns the persisted state for the given step, or `null` if
  /// there is none. If [expectedHash] is provided and the stored
  /// state's `inputs_hash` doesn't match, also returns `null` (stale
  /// state is treated as absent).
  Future<StepState?> read(
    int number,
    String name, {
    String? expectedHash,
  }) async {
    final file = File(_filePath(number, name));
    if (!file.existsSync()) return null;
    final decoded =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final state = StepState.fromJson(decoded);
    if (expectedHash != null && state.inputsHash != expectedHash) {
      return null;
    }
    return state;
  }

  /// Writes [state] to disk, creating `.shipnotes/state/` if needed.
  Future<void> write(StepState state, int number) async {
    await Directory(stateDir).create(recursive: true);
    final file = File(_filePath(number, state.step));
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(state.toJson()),
    );
  }

  /// Deletes `.shipnotes/state/` entirely. Idempotent.
  Future<void> clearAll() async {
    final dir = Directory(stateDir);
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
  }

  /// Deletes state files for step numbers `>= number`.
  Future<void> clearFrom(int number) async {
    final dir = Directory(stateDir);
    if (!dir.existsSync()) return;
    final prefixPattern = RegExp(r'^(\d{2})_');
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final basename = p.basename(entity.path);
      final match = prefixPattern.firstMatch(basename);
      if (match == null) continue;
      if (int.parse(match.group(1)!) >= number) {
        await entity.delete();
      }
    }
  }
}

/// Stable JSON encoding of [inputs] for use as a change-detection
/// hash. Not cryptographic — just canonical. Equal inputs (regardless
/// of map key insertion order) produce equal strings.
String computeInputsHash(Map<String, Object?> inputs) {
  return jsonEncode(_sortedCopy(inputs));
}

Object? _sortedCopy(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: _sortedCopy(value[k])};
  }
  if (value is List) {
    return value.map(_sortedCopy).toList();
  }
  return value;
}
