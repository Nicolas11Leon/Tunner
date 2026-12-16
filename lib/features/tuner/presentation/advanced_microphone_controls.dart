import 'package:flutter/material.dart';
import '../../tuner_viewmodel.dart';
import '../domain/acoustic_rigor_profile.dart';
import '../domain/microphone_calibration_models.dart';
import 'pitch_stability_controls.dart';

/// Construye los controles avanzados de DSP para usuarios pro y productores.
Widget buildAdvancedMicrophoneControls(
  BuildContext context,
  TunerViewModel viewModel,
  MicrophoneCalibrationProfile profile,
  AcousticRigorProfile rigor,
) {
  final palette = viewModel.currentPalette;

  return Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: palette.scaffoldBackground,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: palette.staffLinesColor.withValues(alpha: 0.4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'PARÁMETROS GRANULARES DSP',
              style: TextStyle(
                color: palette.secondaryAccent,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: palette.secondaryAccent.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                rigor.preset.displayName,
                style: TextStyle(
                  color: palette.secondaryAccent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        PitchStabilityControls(
          valueMs: rigor.pitchSmoothingMs,
          onChanged: (value) => viewModel.setAcousticRigorAdvancedParameters(
            pitchSmoothingMs: value,
          ),
        ),
        const SizedBox(height: 14),

        // 1. Claridad Armónica MPM
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Claridad Armónica Mínima:',
              style: TextStyle(color: palette.textColor, fontSize: 12),
            ),
            Text(
              '${(rigor.minClarity * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                color: palette.primaryAccent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
        Slider(
          key: const Key('advanced_clarity_slider'),
          value: rigor.minClarity,
          min: 0.55,
          max: 0.96,
          divisions: 41,
          activeColor: palette.primaryAccent,
          inactiveColor: Colors.white10,
          onChanged: (val) {
            viewModel.setAcousticRigorAdvancedParameters(minClarity: val);
          },
        ),

        // 2. Tolerancia de Tono (Tone Lock Cents)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Tolerancia de Tono (Tone Lock):',
              style: TextStyle(color: palette.textColor, fontSize: 12),
            ),
            Text(
              '±${rigor.maxCentsDeviation.toStringAsFixed(0)} cents',
              style: TextStyle(
                color: palette.secondaryAccent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
        Slider(
          key: const Key('advanced_cents_slider'),
          value: rigor.maxCentsDeviation,
          min: 10.0,
          max: 60.0,
          divisions: 25,
          activeColor: palette.secondaryAccent,
          inactiveColor: Colors.white10,
          onChanged: (val) {
            viewModel.setAcousticRigorAdvancedParameters(
              maxCentsDeviation: val,
            );
          },
        ),

        // 3. Estabilidad Temporal (Frames de Confirmación)
        Text(
          'Frames de Confirmación (Latencia vs. Estabilidad):',
          style: TextStyle(color: palette.textColor, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Row(
          children: [1, 2, 3, 4].map((frames) {
            final isSel = rigor.minConsecutiveFrames == frames;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isSel
                        ? palette.primaryAccent.withValues(alpha: 0.2)
                        : Colors.transparent,
                    side: BorderSide(
                      color: isSel
                          ? palette.primaryAccent
                          : palette.staffLinesColor.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () {
                    viewModel.setAcousticRigorAdvancedParameters(
                      minConsecutiveFrames: frames,
                    );
                  },
                  child: Text(
                    '${frames}F (~${(frames * 23)}ms)',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      color: isSel
                          ? palette.primaryAccent
                          : palette.textMutedColor,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),

        // 4. Umbral de Noise Gate
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Umbral Noise Gate:',
              style: TextStyle(color: palette.textColor, fontSize: 12),
            ),
            Text(
              '${(profile.noiseGateThreshold * 1000).toStringAsFixed(1)} mRMS',
              style: TextStyle(
                color: palette.secondaryAccent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
        Slider(
          key: const Key('advanced_noise_gate_slider'),
          value: profile.noiseGateThreshold.clamp(0.001, 0.080),
          min: 0.001,
          max: 0.080,
          divisions: 30,
          activeColor: palette.secondaryAccent,
          inactiveColor: Colors.white10,
          onChanged: (val) {
            viewModel.setAcousticRigorAdvancedParameters(
              noiseGateThreshold: val,
            );
          },
        ),

        // 5. Ganancia Digital Pre-Amp
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Ganancia Digital de Entrada:',
              style: TextStyle(color: palette.textColor, fontSize: 12),
            ),
            Text(
              '${profile.digitalGain.toStringAsFixed(1)}x',
              style: TextStyle(
                color: palette.primaryAccent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
        Slider(
          key: const Key('advanced_gain_slider'),
          value: profile.digitalGain,
          min: 0.2,
          max: 5.0,
          divisions: 24,
          activeColor: palette.primaryAccent,
          inactiveColor: Colors.white10,
          onChanged: (val) {
            viewModel.setAcousticRigorAdvancedParameters(digitalGain: val);
          },
        ),

        // 6. Switches: Aislamiento por Tesitura y DC-Blocker
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Aislamiento por Tesitura Instrumental',
                      style: TextStyle(color: palette.textColor, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Confina la detección al registro físico del instrumento activo',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('advanced_isolation_switch'),
                activeThumbColor: palette.primaryAccent,
                value: rigor.enableInstrumentIsolation,
                onChanged: (val) {
                  viewModel.setAcousticRigorAdvancedParameters(
                    enableInstrumentIsolation: val,
                  );
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Filtro DC-Blocker (15 Hz)',
                      style: TextStyle(color: palette.textColor, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Elimina polarización de corriente continua de interfaces de audio',
                      style: TextStyle(
                        color: palette.textMutedColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                activeThumbColor: palette.secondaryAccent,
                value: profile.enableDcBlocker,
                onChanged: (val) {
                  viewModel.setAcousticRigorAdvancedParameters(
                    enableDcBlocker: val,
                  );
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
