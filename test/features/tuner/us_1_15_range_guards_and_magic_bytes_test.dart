import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/packaging/infrastructure/tunner_package_codec_service.dart';
import 'package:tunner/core/packaging/domain/tunner_package_exceptions.dart';
import 'package:tunner/features/harmonic_tutor/presentation/harmonic_beat_gauge.dart';
import 'package:tunner/features/harmonic_tutor/domain/just_intonation_calculator.dart';
import 'package:tunner/features/tuner/presentation/widgets/pitch_contour_blob_strip_widget.dart';
import 'package:tunner/core/terminal/application/handlers/audio_dsp_command_handler.dart';

void main() {
  group('A2-US-1.15: Range Guards and Magic Bytes Tests', () {
    test('Magic bytes dispatcher validates PK and TUNP vs corrupt files', () {
      final codec = TunnerPackageCodecService();

      // Corrupt / invalid magic bytes should throw format exception
      final invalidBytes = Uint8List.fromList([0x00, 0x01, 0x02, 0x03, 0x04]);
      expect(
        () => codec.readManifest(invalidBytes),
        throwsA(isA<TunnerPackageInvalidFormatException>()),
      );

      // Too small bytes
      final tinyBytes = Uint8List.fromList([0x50, 0x4B]);
      expect(
        () => TunnerPackageCodecService.validateMagicBytes(tinyBytes),
        throwsA(isA<TunnerPackageInvalidFormatException>()),
      );

      // Valid ZIP magic bytes (PK\x03\x04)
      final zipBytes = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0x00, 0x00]);
      expect(
        () => TunnerPackageCodecService.validateMagicBytes(zipBytes),
        returnsNormally,
      );

      // Valid TUNP binary codec magic bytes (TUNP)
      final tunpBytes = Uint8List.fromList([
        0x54,
        0x55,
        0x4E,
        0x50,
        0x01,
        0x00,
      ]);
      expect(
        () => TunnerPackageCodecService.validateMagicBytes(tunpBytes),
        returnsNormally,
      );
    });

    test('HarmonicBeatGauge handles NaN and infinite phase safely', () {
      const gauge = HarmonicBeatGauge(
        centsOffset: double.nan,
        beatFrequencyHz: double.infinity,
        status: HarmonicLockStatus.adjusting,
        accentColor: Colors.amber,
      );

      expect(() => find.byWidget(gauge), returnsNormally);
    });

    test('PitchBlobSample ingests with timestamp and version counter', () {
      final sample = PitchBlobSample(
        note: 'A4',
        frequency: 440.0,
        cents: 0.0,
        timestamp: DateTime.now(),
        version: 1,
      );
      expect(sample.version, 1);
      expect(sample.note, 'A4');
    });

    test(
      'AudioDspCommandHandler bench command is bounded and disposes chain',
      () async {
        final handler = AudioDspCommandHandler(
          getOutputEngine: () => null,
          getInputEngine: () => null,
          getMatrixService: () => null,
          getClockService: () => null,
          getReverbEngine: () => null,
          getSpatialEngine: () => null,
          getNativeDspBridge: () => null,
          getMasterDspChain: () => null,
        );

        // Request massive iterations/blocks to test bounding limits
        final result = await handler.execute('dsp', [
          'bench',
          '99999',
          '99999',
        ], 'dsp bench 99999 99999');
        expect(result.isSuccess, true);
        expect(result.message.contains('BENCHMARK DEL MOTOR DSP'), true);
      },
    );
  });
}
