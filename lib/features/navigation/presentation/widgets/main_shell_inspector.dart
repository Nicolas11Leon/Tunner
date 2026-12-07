import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../tuner_viewmodel.dart';
import '../../../ear_training/presentation/blind_ear_trainer_modal.dart';
import '../../../../core/design_system/studio_design_system.dart';
import '../../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../harmonic_tutor/presentation/harmonic_tutor_modal.dart';
import '../../../harmonic_tutor/presentation/harmonic_tutor_view_model.dart';
import '../../../media_vault/presentation/media_vault_workspace_modal.dart';
import '../controllers/main_shell_context.dart';
import '../controllers/main_shell_snapshots.dart';

class MainShellInspector {
  final MainShellContext ctx;

  const MainShellInspector(this.ctx);

  Widget buildContextualRightInspectorContent(
    BuildContext context,
    TunerViewModel viewModel,
    StudioDesignTokens tokens,
  ) {
    return Selector<TunerViewModel, RightInspectorSnapshot>(
      selector: (_, TunerViewModel vm) =>
          RightInspectorSnapshot.fromViewModel(vm),
      builder: (BuildContext context, RightInspectorSnapshot inspector, _) {
        return Container(
          key: const Key('main_shell_live_inspector_context_card'),
          padding: const EdgeInsets.all(8.0),
          decoration: BoxDecoration(
            color: tokens.panelHeaderBackground,
            borderRadius: BorderRadius.circular(tokens.radiusSmall),
            border: Border.all(
              color: tokens.borderHairline,
              width: tokens.borderWidth,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Obra: ${inspector.packageTitle}',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 10.0,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6.0),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('inspector_quick_a4_442_btn'),
                      onPressed: () => viewModel.setReferencePitch(442.0),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.accentPrimary,
                        side: BorderSide(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'A4 = 442 Hz',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('inspector_quick_a4_440_btn'),
                      onPressed: () => viewModel.setReferencePitch(440.0),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.textSecondary,
                        side: BorderSide(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'A4 = 440 Hz',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6.0),
              OutlinedButton(
                key: const Key('inspector_quick_toggle_drone_btn'),
                onPressed: () => viewModel.toggleDrone(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: inspector.isDronePlaying
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                  side: BorderSide(
                    color: inspector.isDronePlaying
                        ? tokens.accentPrimary
                        : tokens.borderHairline,
                    width: tokens.borderWidth,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  inspector.isDronePlaying ? 'Detener Dron' : 'Activar Dron',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              const SizedBox(height: 8.0),
              buildActiveTabInspectorSection(
                context,
                viewModel,
                inspector,
                tokens,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget buildActiveTabInspectorSection(
    BuildContext context,
    TunerViewModel viewModel,
    RightInspectorSnapshot inspector,
    StudioDesignTokens tokens,
  ) {
    final rackVm = ctx.currentIndex == 3
        ? ctx.modularRackViewModel
        : ctx.modularRackViewModelOrNull;
    final djVm = ctx.currentIndex == 5
        ? ctx.djConsoleViewModel
        : ctx.djConsoleViewModelOrNull;
    return ListenableBuilder(
      listenable: Listenable.merge([?rackVm, ?djVm]),
      builder: (context, _) {
        final (String title, Widget detail) = switch (ctx.currentIndex) {
          0 => (
            'Contexto: Hub de Estudio',
            OutlinedButton(
              key: const Key('inspector_tab0_open_vault_btn'),
              onPressed: () => MediaVaultWorkspaceModal.show(
                context,
                viewModel: ctx.mediaVaultViewModel,
              ),
              style: inspectorActionButtonStyle(tokens, tokens.accentPrimary),
              child: const Text(
                'Abrir Bóveda Multimedia',
                style: TextStyle(fontSize: 9.5, fontFamily: 'monospace'),
              ),
            ),
          ),
          1 => (
            'Contexto: Afinador Estroboscópico',
            Text(
              'Temperamento: ${inspector.temperamentName}',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 9.5,
                fontFamily: 'monospace',
              ),
            ),
          ),
          2 => (
            'Contexto: Conservatorio & Pedagogía',
            OutlinedButton(
              key: const Key('inspector_tab2_open_ear_trainer_btn'),
              onPressed: () => BlindEarTrainerModal.show(context, viewModel),
              style: inspectorActionButtonStyle(tokens, tokens.accentPrimary),
              child: const Text(
                'Entrenador Auditivo Ebbinghaus',
                style: TextStyle(fontSize: 9.5, fontFamily: 'monospace'),
              ),
            ),
          ),
          3 => (
            'Contexto: Rack Modular DSP',
            Text(
              'Módulos en Rack: ${ctx.modularRackViewModelOrNull?.activeModules.length ?? 0}',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 9.5,
                fontFamily: 'monospace',
              ),
            ),
          ),
          4 => (
            'Contexto: Notación SMuFL',
            Text(
              'Compases: ${inspector.totalMeasures} • ${inspector.bpm} BPM',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 9.5,
                fontFamily: 'monospace',
              ),
            ),
          ),
          5 => (
            'Contexto: Estación DJ Dual',
            Text(
              'Deck A: ${ctx.djConsoleViewModelOrNull?.deckA.bpm.toStringAsFixed(1) ?? '0.0'} BPM | Deck B: ${ctx.djConsoleViewModelOrNull?.deckB.bpm.toStringAsFixed(1) ?? '0.0'} BPM',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 9.5,
                fontFamily: 'monospace',
              ),
            ),
          ),
          _ => ('Contexto: Hub de Estudio', const SizedBox.shrink()),
        };

        return Container(
          key: Key('inspector_tab_context_section_${ctx.currentIndex}'),
          padding: const EdgeInsets.only(top: 8.0),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: tokens.borderHairline,
                width: tokens.borderWidth,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: tokens.accentPrimary,
                  fontSize: 9.5,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6.0),
              detail,
            ],
          ),
        );
      },
    );
  }

  ButtonStyle inspectorActionButtonStyle(
    StudioDesignTokens tokens,
    Color foregroundColor,
  ) {
    return OutlinedButton.styleFrom(
      foregroundColor: foregroundColor,
      side: BorderSide(color: tokens.borderHairline, width: tokens.borderWidth),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      minimumSize: Size.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  void openHarmonicTutor(TunerViewModel viewModel) {
    final tutorVm = HarmonicTutorViewModel(
      initialRootFrequency: viewModel.frequency,
      initialRootNoteName: viewModel.noteName,
      onPlayDroneSamples: (samples, sampleRate) {
        final wavBytes = const CanonicalWavCodec().encodeMono16Bit(
          Float64List.fromList(samples),
          sampleRate: sampleRate,
        );
        unawaited(viewModel.audioSynthesizer.startDroneLoop(wavBytes));
      },
      onStopDrone: () {
        unawaited(viewModel.audioSynthesizer.stopDroneLoop());
      },
    );
    void onTelemetry() {
      final freq = viewModel.telemetryListenable.value.frequency;
      if (freq > 0.0) {
        tutorVm.onPitchDetected(freq);
      }
    }

    viewModel.telemetryListenable.addListener(onTelemetry);
    unawaited(
      HarmonicTutorModal.show(
        ctx.context,
        viewModel: tutorVm,
        palette: viewModel.currentPalette,
        isMicrophoneActive: () => viewModel.isRecording,
        onToggleMicrophone: viewModel.toggleRecording,
        microphoneListenable: viewModel,
      ).whenComplete(() {
        viewModel.telemetryListenable.removeListener(onTelemetry);
        tutorVm.dispose();
      }),
    );
  }
}
