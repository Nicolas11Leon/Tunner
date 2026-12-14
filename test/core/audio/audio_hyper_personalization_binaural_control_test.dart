import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/presentation/panels/audio_hyper_personalization_panel.dart';
import 'package:tunner/core/design_system/studio_design_tokens.dart';

void main() {
  testWidgets('azimuth control is labeled and follows preset bypass', (
    tester,
  ) async {
    final service = StudioAudioDeviceMatrixService(
      outputEngine: MemoryStudioAudioEngine(),
      inputEngine: MemoryStudioAudioInputEngine(),
      headless: true,
    );
    addTearDown(service.dispose);

    await service.applyAudioProfilePreset(
      AudioProfilePresetEntity.headphoneBinauralPractice,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AudioHyperPersonalizationPanel(
            tokens: StudioDesignTokens.studioDark,
            matrix: service.matrix,
            matrixService: service,
          ),
        ),
      ),
    );

    expect(find.text('PANORAMA BINAURAL SIMPLE'), findsOneWidget);
    expect(find.text('HABILITADO'), findsOneWidget);
    var slider = tester.widget<Slider>(
      find.byKey(const Key('practice_binaural_panner_azimuth')),
    );
    expect(slider.min, -180.0);
    expect(slider.max, 180.0);
    expect(slider.onChanged, isNotNull);
    await tester.drag(
      find.byKey(const Key('practice_binaural_panner_azimuth')),
      const Offset(120, 0),
    );
    await tester.pump();
    expect(service.matrix.binauralPannerAzimuthDegrees, isNot(0.0));

    await service.applyAudioProfilePreset(AudioProfilePresetEntity.powerSaver);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AudioHyperPersonalizationPanel(
            tokens: StudioDesignTokens.studioDark,
            matrix: service.matrix,
            matrixService: service,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const Key('practice_binaural_panner_status')),
      findsOneWidget,
    );
    expect(find.text('BYPASS'), findsWidgets);
    slider = tester.widget<Slider>(
      find.byKey(const Key('practice_binaural_panner_azimuth')),
    );
    expect(slider.onChanged, isNull);
  });
}
