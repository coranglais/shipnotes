import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shipnotes/src/state.dart';
import 'package:test/test.dart';

void main() {
  group('StateStore', () {
    late Directory tempDir;
    late StateStore store;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('shipnotes_state_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      store = StateStore(workingDirectory: tempDir.path);
    });

    test('write then read round-trips', () async {
      final original = StepState(
        step: 'preflight',
        ranAt: DateTime.parse('2026-04-23T10:00:00Z'),
        inputsHash: 'abc123',
        outputs: {'foo': 'bar', 'count': 42},
      );
      await store.write(original, 1);
      final read = await store.read(1, 'preflight');
      expect(read, isNotNull);
      expect(read!.step, 'preflight');
      expect(read.ranAt.toUtc(), DateTime.parse('2026-04-23T10:00:00Z'));
      expect(read.inputsHash, 'abc123');
      expect(read.outputs['foo'], 'bar');
      expect(read.outputs['count'], 42);
    });

    test('missing file returns null', () async {
      final read = await store.read(1, 'preflight');
      expect(read, isNull);
    });

    test(
      'stale hash returns null when expectedHash does not match stored hash',
      () async {
        await store.write(
          StepState(
            step: 'preflight',
            ranAt: DateTime.now(),
            inputsHash: 'stored_hash',
            outputs: const {},
          ),
          1,
        );
        expect(
          await store.read(1, 'preflight', expectedHash: 'different_hash'),
          isNull,
        );
        // Same hash still reads successfully.
        expect(
          await store.read(1, 'preflight', expectedHash: 'stored_hash'),
          isNotNull,
        );
      },
    );

    test('.shipnotes/state/ is created when writing if missing', () async {
      final stateDir = Directory(p.join(tempDir.path, '.shipnotes', 'state'));
      expect(stateDir.existsSync(), isFalse);
      await store.write(
        StepState(
          step: 's',
          ranAt: DateTime.now(),
          inputsHash: 'h',
          outputs: const {},
        ),
        1,
      );
      expect(stateDir.existsSync(), isTrue);
    });

    test('clearAll removes all state', () async {
      await store.write(
        StepState(
          step: 'a',
          ranAt: DateTime.now(),
          inputsHash: 'x',
          outputs: const {},
        ),
        1,
      );
      await store.write(
        StepState(
          step: 'b',
          ranAt: DateTime.now(),
          inputsHash: 'y',
          outputs: const {},
        ),
        2,
      );
      await store.clearAll();
      expect(await store.read(1, 'a'), isNull);
      expect(await store.read(2, 'b'), isNull);
    });

    test(
      'clearFrom removes state from step N onward, keeping earlier steps',
      () async {
        for (var i = 1; i <= 5; i++) {
          await store.write(
            StepState(
              step: 'step$i',
              ranAt: DateTime.now(),
              inputsHash: 'h$i',
              outputs: const {},
            ),
            i,
          );
        }
        await store.clearFrom(3);
        expect(await store.read(1, 'step1'), isNotNull);
        expect(await store.read(2, 'step2'), isNotNull);
        expect(await store.read(3, 'step3'), isNull);
        expect(await store.read(4, 'step4'), isNull);
        expect(await store.read(5, 'step5'), isNull);
      },
    );
  });

  group('computeInputsHash', () {
    test('same inputs with different key order produce equal hashes', () {
      final h1 = computeInputsHash({'b': 2, 'a': 1});
      final h2 = computeInputsHash({'a': 1, 'b': 2});
      expect(h1, h2);
    });

    test('different inputs produce different hashes', () {
      final h1 = computeInputsHash({'a': 1});
      final h2 = computeInputsHash({'a': 2});
      expect(h1, isNot(h2));
    });

    test('nested maps are also key-sorted for stability', () {
      final h1 = computeInputsHash({
        'outer': {'b': 2, 'a': 1},
      });
      final h2 = computeInputsHash({
        'outer': {'a': 1, 'b': 2},
      });
      expect(h1, h2);
    });
  });
}
