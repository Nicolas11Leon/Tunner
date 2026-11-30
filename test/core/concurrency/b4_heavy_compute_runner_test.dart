import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/app/studio_composition_root.dart';
import 'package:tunner/core/concurrency/domain/i_heavy_compute_runner.dart';
import 'package:tunner/core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';

import '../../helpers/event_loop_liveness.dart';

/// Trabajo CPU-bound puro y enviable entre Isolates (funcion de nivel superior).
double _burn(int iterations) {
  var acc = 0.0;
  for (var i = 0; i < iterations; i++) {
    acc += math.sin(i * 0.001) * math.cos(i * 0.002);
  }
  return acc;
}

int _throwing() => throw const FormatException('fallo del trabajo');

void main() {
  group('B4: IHeavyComputeRunner', () {
    test('IsolateHeavyComputeRunner mantiene vivo el event loop (L >= 0.5) '
        'mientras que el ejecutor en linea lo bloquea (L < 0.2)', () async {
      await runInBackground<void>(() {}); // calentamiento del pool
      _burn(10000); // calentamiento JIT

      final scaled = scaleUntilSyncDuration(
        initialSize: 2000000,
        maxSize: 400000000,
        buildAndRun: (n) => measureSyncDuration(() => _burn(n)),
      );
      final n = scaled.size;
      expect(scaled.syncDuration.inMilliseconds, greaterThanOrEqualTo(300));

      final expected = _burn(n);

      const isolateRunner = IsolateHeavyComputeRunner();
      late double offloaded;
      final alive = await measureEventLoopLiveness(() async {
        offloaded = await isolateRunner.run(() => _burn(n));
      });

      const inlineRunner = InlineHeavyComputeRunner();
      late double inlineResult;
      final blocked = await measureEventLoopLiveness(() async {
        inlineResult = await inlineRunner.run(() => _burn(n));
      });

      printOnFailure('Ts=${scaled.syncDuration} alive=$alive blocked=$blocked');
      expect(offloaded, closeTo(expected, 1e-6));
      expect(inlineResult, closeTo(expected, 1e-6));
      expect(alive.ratio, greaterThanOrEqualTo(0.5), reason: '$alive');
      expect(blocked.ratio, lessThan(0.2), reason: '$blocked');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test(
      'StudioCompositionRoot cablea IsolateHeavyComputeRunner en TunerViewModel',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final tempDir = await Directory.systemTemp.createTemp(
          'tunner_b4_root_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });
        final root = StudioCompositionRoot.create(
          isolatedServices: true,
          rootDirectoryProvider: () async => tempDir,
          disablePlatformPlugins: true,
        );
        final tvm = root.createTunerViewModel(seedDefaults: false);

        expect(tvm.heavyComputeRunner, isA<IsolateHeavyComputeRunner>());

        tvm.dispose();
        root.dispose();
      },
    );

    test('las excepciones del trabajo se propagan al llamador', () async {
      await expectLater(
        const IsolateHeavyComputeRunner().run<int>(_throwing),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        const InlineHeavyComputeRunner().run<int>(_throwing),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
