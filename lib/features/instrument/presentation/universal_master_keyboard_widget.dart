import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/design_system/studio_design_system.dart';
import 'package:flutter/services.dart';
import '../../../core/domain/theory/theory.dart' hide Key;
import '../../audio_synthesizer/domain/i_audio_synthesizer_service.dart';
import '../domain/instrument_customization_profile.dart';
import '../domain/musical_phrase_entity.dart';
import '../domain/procedural_instrument_synthesizer.dart';
import 'instrument_customization_modal.dart';
import 'visual_interface_profile_ui_ext.dart';

/// Teclado Maestro Emulador Universal Polifónico y Reproductor de Estrofas.
/// Permite simular y escuchar cualquier nota, acorde o frase musical estructurada
/// en el instrumento activo con todas sus personalizaciones tímbricas y microtonales.
class UniversalMasterKeyboardWidget extends StatefulWidget {
  final InstrumentCustomizationProfile customization;
  final ValueChanged<InstrumentCustomizationProfile>? onCustomizationUpdated;
  final ValueChanged<double>?
  onNotePlayed; // Retorna la frecuencia en Hz ejecutada
  final IAudioSynthesizerService? audioSynthesizer;

  const UniversalMasterKeyboardWidget({
    super.key,
    required this.customization,
    this.onCustomizationUpdated,
    this.onNotePlayed,
    this.audioSynthesizer,
  });

  static void show(
    BuildContext context, {
    required InstrumentCustomizationProfile customization,
    ValueChanged<InstrumentCustomizationProfile>? onUpdated,
    IAudioSynthesizerService? audioSynthesizer,
  }) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: StudioThemeScope.tokensOf(
          context,
        ).panelHeaderBackground,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: UniversalMasterKeyboardWidget(
            customization: customization,
            onCustomizationUpdated: onUpdated,
            audioSynthesizer: audioSynthesizer,
          ),
        ),
      ),
    );
  }

  @override
  State<UniversalMasterKeyboardWidget> createState() =>
      _UniversalMasterKeyboardWidgetState();
}

class _UniversalMasterKeyboardWidgetState
    extends State<UniversalMasterKeyboardWidget> {
  late InstrumentCustomizationProfile _profile;
  late final IAudioSynthesizerService _audioService;
  int _octaveShift = 4; // C4 por defecto
  MusicalPhraseEntity _selectedPhrase =
      MusicalPhraseEntity.majorConcertArpeggio;
  bool _isPlayingPhrase = false;
  final Set<int> _activePlayingNotes = <int>{};
  bool _isSustainActive = false;
  Timer? _phraseTimer;

  @override
  void initState() {
    super.initState();
    _profile = widget.customization;
    _audioService =
        widget.audioSynthesizer ?? const NoOpAudioSynthesizerService();
  }

  @override
  void didUpdateWidget(covariant UniversalMasterKeyboardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customization != widget.customization) {
      _profile = widget.customization;
    }
  }

  @override
  void dispose() {
    _phraseTimer?.cancel();
    if (widget.audioSynthesizer == null) {
      _audioService.dispose();
    }
    super.dispose();
  }

  KeyEventResult _handlePhysicalKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final baseMidi = (_octaveShift + 1) * 12; // C4 = 60
    final keyMap = <LogicalKeyboardKey, int>{
      LogicalKeyboardKey.keyA: baseMidi, // C
      LogicalKeyboardKey.keyW: baseMidi + 1, // C#
      LogicalKeyboardKey.keyS: baseMidi + 2, // D
      LogicalKeyboardKey.keyE: baseMidi + 3, // D#
      LogicalKeyboardKey.keyD: baseMidi + 4, // E
      LogicalKeyboardKey.keyF: baseMidi + 5, // F
      LogicalKeyboardKey.keyT: baseMidi + 6, // F#
      LogicalKeyboardKey.keyG: baseMidi + 7, // G
      LogicalKeyboardKey.keyY: baseMidi + 8, // G#
      LogicalKeyboardKey.keyH: baseMidi + 9, // A
      LogicalKeyboardKey.keyU: baseMidi + 10, // A#
      LogicalKeyboardKey.keyJ: baseMidi + 11, // B
      LogicalKeyboardKey.keyK: baseMidi + 12, // C5
    };

    if (keyMap.containsKey(event.logicalKey)) {
      _playNote(keyMap[event.logicalKey]!);
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (_octaveShift > 1) {
        setState(() => _octaveShift--);
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyX) {
      if (_octaveShift < 7) {
        setState(() => _octaveShift++);
      }
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _playNote(int midiNote) {
    final freqHz = _profile.calculateFrequencyForMidiNote(midiNote);
    widget.onNotePlayed?.call(freqHz);

    final double duration = _isSustainActive ? 2.2 : 0.8;

    // Sintetizar muestras acústicas con timbre y envolvente ADSR real
    final floatSamples = ProceduralInstrumentSynthesizer.synthesizeCustomNote(
      customization: _profile,
      frequencyHz: freqHz,
      durationSeconds: duration,
    );

    // Emitir sonido físico audible en parlantes / auriculares
    final wavBytes = ProceduralInstrumentSynthesizer.floatBufferToWavBytes(
      floatSamples,
    );
    unawaited(_audioService.playPcmWav(wavBytes, volume: 0.85));

    setState(() => _activePlayingNotes.add(midiNote));
    final decayMs = _isSustainActive ? 900 : 220;
    Future<void>.delayed(Duration(milliseconds: decayMs), () {
      if (mounted) {
        setState(() => _activePlayingNotes.remove(midiNote));
      }
    });
  }

  void _togglePlayPhrase() {
    if (_isPlayingPhrase) {
      _phraseTimer?.cancel();
      setState(() {
        _isPlayingPhrase = false;
        _activePlayingNotes.clear();
      });
      return;
    }

    // Sintetizar el buffer de la estrofa completa
    ProceduralInstrumentSynthesizer.synthesizePhrase(
      customization: _profile,
      phrase: _selectedPhrase,
    );

    setState(() => _isPlayingPhrase = true);

    int noteIndex = 0;
    final tempoMap = TempoMap.constant(_selectedPhrase.defaultBpm.toDouble());
    final secondsPerTick =
        ticksToMs(legacyTickToPpq960Factor, tempoMap) / 1000.0;

    void playNext() {
      if (!mounted || !_isPlayingPhrase) return;
      if (noteIndex >= _selectedPhrase.notes.length) {
        setState(() {
          _isPlayingPhrase = false;
          _activePlayingNotes.clear();
        });
        return;
      }

      final note = _selectedPhrase.notes[noteIndex];
      final noteDurationMs = (note.durationTicks * secondsPerTick * 1000)
          .toInt();

      if (!note.isRest) {
        _playNote(note.midiNote);
      } else {
        setState(() => _activePlayingNotes.clear());
      }

      noteIndex++;
      _phraseTimer = Timer(Duration(milliseconds: noteDurationMs), playNext);
    }

    playNext();
  }

  @override
  Widget build(BuildContext context) {
    final instrument = _profile.instrument;
    final primaryColor = instrument.visualProfile.primaryAccentColor;
    final baseMidi = (_octaveShift + 1) * 12;

    return Focus(
      autofocus: true,
      onKeyEvent: _handlePhysicalKey,
      child: Container(
        height: 480,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: StudioThemeScope.tokensOf(context).panelHeaderBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Barra de cabecera con selector de octava y acceso a personalización
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Text(
                        instrument.visualProfile.smuflGlyph,
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'TECLADO MAESTRO • ${instrument.displayName.toUpperCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: primaryColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.moduleTuner,
                    color: primaryColor,
                    size: 20,
                    tintCustomAsset: true,
                  ),
                  tooltip: 'Personalizar Afinación & Timbre',
                  onPressed: () {
                    InstrumentCustomizationModal.show(
                      context,
                      currentProfile: _profile,
                      onUpdated: (newProf) {
                        setState(() => _profile = newProf);
                        widget.onCustomizationUpdated?.call(newProf);
                      },
                    );
                  },
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Selector de Estrofas Musicales / Frases
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  StudioIcon(
                    StudioIconId.moduleScoreSheet,
                    color: StudioThemeScope.tokensOf(context).accentPrimary,
                    size: 18,
                    tintCustomAsset: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<MusicalPhraseEntity>(
                        value: _selectedPhrase,
                        dropdownColor: StudioThemeScope.tokensOf(
                          context,
                        ).elevatedSurface,
                        isDense: true,
                        isExpanded: true,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                        items: MusicalPhraseEntity.canonicalPhrases.map((
                          phrase,
                        ) {
                          return DropdownMenuItem(
                            value: phrase,
                            child: Text(
                              phrase.title,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          );
                        }).toList(),
                        onChanged: (phrase) {
                          if (phrase != null) {
                            setState(() => _selectedPhrase = phrase);
                          }
                        },
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isPlayingPhrase
                          ? StudioThemeScope.tokensOf(context).accentDanger
                          : primaryColor,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                    ),
                    icon: Icon(
                      _isPlayingPhrase ? Icons.stop : Icons.play_arrow,
                      size: 16,
                    ),
                    label: Text(
                      _isPlayingPhrase ? 'PARAR' : 'REPRODUCIR ESTROFA',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: _togglePlayPhrase,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Barra de controles de octava (- / +)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const StudioIcon(
                    StudioIconId.uiAddRemove,
                    color: Colors.white70,
                    size: 22,
                    tintCustomAsset: true,
                  ),
                  tooltip: 'Bajar Octava',
                  onPressed: _octaveShift > 1
                      ? () => setState(() => _octaveShift--)
                      : null,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'OCTAVA: C$_octaveShift - B${_octaveShift + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const StudioIcon(
                    StudioIconId.uiAddRemove,
                    color: Colors.white70,
                    size: 22,
                    tintCustomAsset: true,
                  ),
                  tooltip: 'Subir Octava',
                  onPressed: _octaveShift < 7
                      ? () => setState(() => _octaveShift++)
                      : null,
                ),
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('keyboard_sustain_btn'),
                  icon: Icon(
                    Icons.surround_sound_rounded,
                    color: _isSustainActive ? primaryColor : Colors.white54,
                    size: 22,
                  ),
                  tooltip: _isSustainActive
                      ? 'Sostenido: ACTIVO'
                      : 'Sostenido: INACTIVO',
                  onPressed: () =>
                      setState(() => _isSustainActive = !_isSustainActive),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Teclado cromático polifónico interactivo (2 octavas)
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const totalWhiteKeys = 14;
                  final whiteKeyWidth = constraints.maxWidth / totalWhiteKeys;
                  final blackKeyWidth = whiteKeyWidth * 0.65;
                  final blackKeyHeight = constraints.maxHeight * 0.62;

                  final whiteOffsets = [0, 2, 4, 5, 7, 9, 11];
                  final whiteNames = [
                    'Do',
                    'Re',
                    'Mi',
                    'Fa',
                    'Sol',
                    'La',
                    'Si',
                  ];
                  final hasBlackKeyAfter = [
                    true,
                    true,
                    false,
                    true,
                    true,
                    true,
                    false,
                  ];

                  return Stack(
                    children: [
                      // Capa de teclas blancas
                      Row(
                        children: List.generate(totalWhiteKeys, (i) {
                          final octave = i ~/ 7;
                          final noteIdx = i % 7;
                          final midiNote =
                              baseMidi + octave * 12 + whiteOffsets[noteIdx];
                          final isHit = _activePlayingNotes.contains(midiNote);

                          return Expanded(
                            child: GestureDetector(
                              onTapDown: (_) => _playNote(midiNote),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 60),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 1.0,
                                ),
                                decoration: BoxDecoration(
                                  color: isHit
                                      ? primaryColor
                                      : StudioThemeScope.tokensOf(
                                          context,
                                        ).textPrimary,
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(8),
                                  ),
                                  border: Border.all(color: Colors.black26),
                                ),
                                alignment: Alignment.bottomCenter,
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  '${whiteNames[noteIdx]}${_octaveShift + octave}',
                                  style: TextStyle(
                                    color: isHit
                                        ? Colors.black
                                        : Colors.black87,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),

                      // Capa de teclas negras
                      for (int i = 0; i < totalWhiteKeys - 1; i++)
                        if (hasBlackKeyAfter[i % 7])
                          Positioned(
                            left: (i + 1) * whiteKeyWidth - (blackKeyWidth / 2),
                            top: 0,
                            width: blackKeyWidth,
                            height: blackKeyHeight,
                            child: Builder(
                              builder: (context) {
                                final octave = i ~/ 7;
                                final noteIdx = i % 7;
                                final midiNote =
                                    baseMidi +
                                    octave * 12 +
                                    whiteOffsets[noteIdx] +
                                    1;
                                final isHit = _activePlayingNotes.contains(
                                  midiNote,
                                );

                                return GestureDetector(
                                  onTapDown: (_) => _playNote(midiNote),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 60),
                                    decoration: BoxDecoration(
                                      color: isHit
                                          ? primaryColor
                                          : StudioThemeScope.tokensOf(
                                              context,
                                            ).panelHeaderBackground,
                                      borderRadius: const BorderRadius.vertical(
                                        bottom: Radius.circular(6),
                                      ),
                                      border: Border.all(
                                        color: isHit
                                            ? primaryColor
                                            : Colors.white12,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black54,
                                          blurRadius: 4,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
