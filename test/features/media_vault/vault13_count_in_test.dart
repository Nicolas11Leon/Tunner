import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/timeline_project_entity.dart';
import 'package:tunner/features/media_vault/domain/vault_count_in.dart';
import 'package:tunner/features/media_vault/presentation/vault_count_in_worker.dart';
import 'package:tunner/features/media_vault/domain/vault_loopback_signal.dart';

void main() {
  final pcm = VaultLoopbackSignal.reference(32000);
  final backing = VaultLoopbackSignal.wav(pcm, 32000);

  test('coloca pulsos según el compás y conserva el audio original', () async {
    final result = await prepareVaultCountIn(
      backing: backing,
      bpm: 93.5,
      numerator: 6,
      denominator: 8,
      bars: 2,
    );
    final frames = (32000 * 60 / 93.5 * 4 / 8 * 6 * 2).round();
    expect(result.duration.inMicroseconds, (frames * 1000000 / 32000).round());
    expect(result.wav.sublist(44 + frames * 2), orderedEquals(pcm));
    final prefix = Uint8List.sublistView(result.wav, 44, 44 + frames * 2);
    expect(prefix.any((v) => v != 0), isTrue);
    final secondBar = (32000 * 60 / 93.5 * 4 / 8 * 6).round();
    expect(
      prefix.sublist(secondBar * 2, secondBar * 2 + 100).any((v) => v != 0),
      isTrue,
    );
  });

  test('sin conteo conserva el WAV y rechaza parámetros inválidos', () {
    final result = VaultCountIn.prepare(
      backing: backing,
      bpm: 120,
      numerator: 3,
      denominator: 4,
      bars: 0,
    );
    expect(identical(result.wav, backing), isTrue);
    expect(result.duration, Duration.zero);
    expect(
      () => VaultCountIn.prepare(
        backing: backing,
        bpm: 120,
        numerator: 3,
        denominator: 3,
        bars: 1,
      ),
      throwsArgumentError,
    );
    expect(
      () => VaultCountIn.prepare(
        backing: Uint8List(10),
        bpm: 120,
        numerator: 3,
        denominator: 4,
        bars: 1,
      ),
      throwsFormatException,
    );
  });

  test('persiste el conteo y migra proyectos anteriores', () {
    final project = TimelineProjectEntity.defaultWorkspace().copyWith(
      countInBars: 2,
    );
    expect(TimelineProjectEntity.fromJson(project.toJson()).countInBars, 2);
    final old = project.toJson()..remove('countInBars');
    expect(TimelineProjectEntity.fromJson(old).countInBars, 1);
    old['countInBars'] = 99;
    expect(TimelineProjectEntity.fromJson(old).countInBars, 1);
  });
}
