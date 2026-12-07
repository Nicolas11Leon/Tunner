import '../domain/studio_drag_payload.dart';
import '../domain/studio_drop_action.dart';
import '../domain/studio_drop_target_descriptor.dart';

class _ActionSpec {
  final String actionId;
  final String label;
  final String description;
  final StudioDropModifier? triggerModifier;

  const _ActionSpec({
    required this.actionId,
    required this.label,
    required this.description,
    this.triggerModifier,
  });

  StudioDropAction toAction({
    required bool isPrimary,
    required bool requiresTranscode,
  }) {
    return StudioDropAction(
      actionId: actionId,
      label: label,
      description: description,
      isPrimary: isPrimary,
      requiresTranscode: requiresTranscode,
    );
  }
}

class _ZoneRule {
  final Set<StudioDragPayloadKind> supportedKinds;
  final _ActionSpec Function(StudioDragPayloadKind kind) primaryForKind;
  final List<_ActionSpec> secondaryActions;
  final bool transcodesCompressedAudio;

  const _ZoneRule({
    required this.supportedKinds,
    required this.primaryForKind,
    this.secondaryActions = const <_ActionSpec>[],
    this.transcodesCompressedAudio = true,
  });
}

/// Motor declarativo que evalúa la matriz completa `StudioDragPayloadKind × StudioDropTargetZone`,
/// determina si se requiere transcodificación y resuelve acciones primarias y secundarias.
class StudioDropCompatibilityRegistry {
  /// Extensiones de audio comprimido que requieren transcodificación a PCM antes de ingestión.
  static const Set<String> transcodeAudioExtensions = <String>{
    'mp3',
    'flac',
    'ogg',
    'm4a',
  };

  const StudioDropCompatibilityRegistry();

  /// Evalúa la compatibilidad de [payload] sobre [target] considerando [modifier].
  StudioDropResolution resolve(
    StudioDragPayload payload,
    StudioDropTargetDescriptor target, {
    StudioDropModifier modifier = StudioDropModifier.none,
  }) {
    if (payload.isBatch) {
      return _resolveBatch(payload, target, modifier: modifier);
    }
    return _resolveSingle(payload, target, modifier: modifier);
  }

  /// Devuelve el conjunto de tipos de payload soportados por defecto para una zona.
  Set<StudioDragPayloadKind> supportedKindsForZone(StudioDropTargetZone zone) {
    return Set<StudioDragPayloadKind>.unmodifiable(
      _ruleFor(zone).supportedKinds,
    );
  }

  StudioDropResolution _resolveBatch(
    StudioDragPayload batchPayload,
    StudioDropTargetDescriptor target, {
    required StudioDropModifier modifier,
  }) {
    if (!target.supportsBatch) {
      return StudioDropResolution(
        compatibility: StudioDropCompatibility.incompatible,
        target: target,
        payload: batchPayload,
        incompatibilityReason:
            'El destino "${target.label}" no admite lotes de múltiples elementos.',
      );
    }

    final itemResolutions = <StudioDropResolution>[];
    var anyRequiresTranscode = false;

    for (final item in batchPayload.batchItems) {
      final itemResolution = _resolveSingle(item, target, modifier: modifier);
      if (!itemResolution.isAccepted) {
        return StudioDropResolution(
          compatibility: StudioDropCompatibility.incompatible,
          target: target,
          payload: batchPayload,
          incompatibilityReason:
              'Lote incompatible en "${item.title}": '
              '${itemResolution.incompatibilityReason}',
        );
      }
      if (itemResolution.requiresTranscode) {
        anyRequiresTranscode = true;
      }
      itemResolutions.add(itemResolution);
    }

    final first = itemResolutions.first;
    final basePrimary = first.primaryAction!;
    final count = batchPayload.batchItems.length;

    final batchPrimary = StudioDropAction(
      actionId: 'batch_${basePrimary.actionId}',
      label: '${basePrimary.label} ($count elementos)',
      description:
          'Aplica "${basePrimary.label}" secuencialmente sobre $count elementos.',
      isPrimary: true,
      requiresTranscode: anyRequiresTranscode,
    );

    final batchSecondaries = first.secondaryActions
        .map(
          (action) => StudioDropAction(
            actionId: 'batch_${action.actionId}',
            label: '${action.label} ($count elementos)',
            description: action.description,
            isPrimary: false,
            requiresTranscode: anyRequiresTranscode,
          ),
        )
        .toList(growable: false);

    return StudioDropResolution(
      compatibility: anyRequiresTranscode
          ? StudioDropCompatibility.compatibleWithTranscode
          : StudioDropCompatibility.compatible,
      target: target,
      payload: batchPayload,
      primaryAction: batchPrimary,
      secondaryActions: batchSecondaries,
    );
  }

  StudioDropResolution _resolveSingle(
    StudioDragPayload payload,
    StudioDropTargetDescriptor target, {
    required StudioDropModifier modifier,
  }) {
    final rule = _ruleFor(target.zone);
    final payloadLabel = _kindLabelEs(payload.kind);

    if (target.acceptedKinds.isNotEmpty &&
        !target.acceptedKinds.contains(payload.kind)) {
      return StudioDropResolution(
        compatibility: StudioDropCompatibility.incompatible,
        target: target,
        payload: payload,
        incompatibilityReason:
            'El destino "${target.label}" no acepta elementos de tipo $payloadLabel.',
      );
    }

    if (!rule.supportedKinds.contains(payload.kind)) {
      return StudioDropResolution(
        compatibility: StudioDropCompatibility.incompatible,
        target: target,
        payload: payload,
        incompatibilityReason:
            'La zona "${target.label}" no es compatible con $payloadLabel.',
      );
    }

    final requiresTranscode =
        rule.transcodesCompressedAudio && _needsAudioTranscode(payload);
    final primarySpec = rule.primaryForKind(payload.kind);
    final allSpecs = <_ActionSpec>[primarySpec, ...rule.secondaryActions];

    var promotedIndex = 0;
    if (modifier != StudioDropModifier.none) {
      final matchIndex = allSpecs.indexWhere(
        (spec) => spec.triggerModifier == modifier,
      );
      if (matchIndex >= 0) {
        promotedIndex = matchIndex;
      }
    }

    final primaryAction = allSpecs[promotedIndex].toAction(
      isPrimary: true,
      requiresTranscode: requiresTranscode,
    );

    final secondaryActions = <StudioDropAction>[];
    for (var i = 0; i < allSpecs.length; i++) {
      if (i == promotedIndex) continue;
      secondaryActions.add(
        allSpecs[i].toAction(
          isPrimary: false,
          requiresTranscode: requiresTranscode,
        ),
      );
    }

    return StudioDropResolution(
      compatibility: requiresTranscode
          ? StudioDropCompatibility.compatibleWithTranscode
          : StudioDropCompatibility.compatible,
      target: target,
      payload: payload,
      primaryAction: primaryAction,
      secondaryActions: secondaryActions,
    );
  }

  bool _needsAudioTranscode(StudioDragPayload payload) {
    if (payload.kind != StudioDragPayloadKind.audioFile &&
        payload.kind != StudioDragPayloadKind.mediaClip) {
      return false;
    }
    final ext = payload.resolvedExtension;
    if (ext == null) return false;
    return transcodeAudioExtensions.contains(ext);
  }

  _ZoneRule _ruleFor(StudioDropTargetZone zone) {
    switch (zone) {
      case StudioDropTargetZone.djDeckA:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'load_dj_deck_a',
            label: 'Cargar en Deck A',
            description: 'Carga la pista directamente en el plato DJ Deck A.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'cue_dj_deck_a',
              label: 'Pre-escuchar en Cue (Deck A)',
              description:
                  'Carga la pista en modo pre-escucha sin interrumpir la mezcla.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
            _ActionSpec(
              actionId: 'queue_dj_deck_a',
              label: 'Encolar siguiente en Deck A',
              description:
                  'Añade la pista a la cola de reproducción del Deck A.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.djDeckB:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'load_dj_deck_b',
            label: 'Cargar en Deck B',
            description: 'Carga la pista directamente en el plato DJ Deck B.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'cue_dj_deck_b',
              label: 'Pre-escuchar en Cue (Deck B)',
              description:
                  'Carga la pista en modo pre-escucha sin interrumpir la mezcla.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
            _ActionSpec(
              actionId: 'queue_dj_deck_b',
              label: 'Encolar siguiente en Deck B',
              description:
                  'Añade la pista a la cola de reproducción del Deck B.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.djHotCuePad:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'assign_hot_cue',
            label: 'Asignar a Hot Cue Pad',
            description: 'Asigna el sample al pad de disparo instantáneo.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'assign_hot_cue_loop',
              label: 'Asignar como Loop en Hot Cue',
              description:
                  'Asigna el sample con reproducción en bucle continuo.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.djPatchbayChannel:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.rackTool,
          },
          primaryForKind: (kind) => kind == StudioDragPayloadKind.rackTool
              ? const _ActionSpec(
                  actionId: 'insert_patchbay_fx',
                  label: 'Insertar procesador en canal',
                  description:
                      'Conecta la herramienta como inserción DSP del canal.',
                )
              : const _ActionSpec(
                  actionId: 'route_patchbay_channel',
                  label: 'Enrutar al canal del Patchbay',
                  description:
                      'Enruta la fuente de audio al canal seleccionado.',
                ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'route_patchbay_aux_send',
              label: 'Añadir como envío auxiliar',
              description: 'Conecta en paralelo mediante bus auxiliar.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.djStemsSplitter:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'split_stems',
            label: 'Separar en Stems',
            description: 'Separa la pista en Voz, Batería, Bajo y Otros.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'split_stems_instrumental',
              label: 'Extraer pista instrumental',
              description: 'Genera únicamente el stem instrumental sin voz.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.djConsoleBlueprint:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.djBlueprint,
            StudioDragPayloadKind.projectBundle,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'apply_dj_blueprint',
            label: 'Aplicar Blueprint DJ',
            description: 'Carga el diseño y mapeo MIDI de consola DJ.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'preview_dj_blueprint',
              label: 'Previsualizar Blueprint DJ',
              description:
                  'Muestra la distribución sin reemplazar la configuración actual.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.sheetMusicViewer:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.projectBundle,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'open_sheet_music',
            label: 'Abrir partitura en visor',
            description: 'Renderiza la partitura en el visor SMuFL.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'open_sheet_music_split',
              label: 'Abrir en vista comparativa',
              description:
                  'Abre la partitura junto a la actual en pantalla dividida.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.scoreEditor:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.audioFile,
          },
          primaryForKind: (kind) => kind == StudioDragPayloadKind.audioFile
              ? const _ActionSpec(
                  actionId: 'transcribe_to_score_editor',
                  label: 'Transcribir y abrir en Editor',
                  description:
                      'Transcribe el audio a notación y lo carga en el editor.',
                )
              : const _ActionSpec(
                  actionId: 'load_score_editor',
                  label: 'Cargar en Editor de Partituras',
                  description: 'Reemplaza la partitura activa en el editor.',
                ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_score_editor',
              label: 'Anexar compases al final',
              description:
                  'Agrega el contenido al final de la partitura abierta.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
            _ActionSpec(
              actionId: 'import_score_voice',
              label: 'Importar como nueva voz',
              description:
                  'Añade el contenido como un pentagrama/voz paralela.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.scoreEditorAppend:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.audioFile,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'append_score_editor',
            label: 'Anexar al final de la partitura',
            description:
                'Concatena los compases al final del documento activo.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'insert_score_at_cursor',
              label: 'Insertar en el compás actual',
              description: 'Inserta los compases en la posición del cursor.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.transcriptionFft:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'transcribe_audio_fft',
            label: 'Transcribir audio (FFT)',
            description: 'Analiza el espectro y genera notación musical.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'transcribe_audio_quantized',
              label: 'Transcribir con cuantización estricta',
              description: 'Ajusta automáticamente notas al compás maestro.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.vocalAutotune:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.tuningPreset,
          },
          primaryForKind: (kind) => kind == StudioDragPayloadKind.tuningPreset
              ? const _ActionSpec(
                  actionId: 'apply_vocal_autotune_preset',
                  label: 'Aplicar escala y referencia',
                  description:
                      'Configura la escala objetivo y referencia Hz en Autotune.',
                )
              : const _ActionSpec(
                  actionId: 'load_vocal_autotune',
                  label: 'Cargar toma en Autotune Vocal',
                  description:
                      'Carga la grabación vocal para corrección tonal.',
                ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_vocal_harmony',
              label: 'Añadir como armonía paralela',
              description: 'Superpone la toma como pista de armonía vocal.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.practiceEvaluator:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'load_practice_evaluator',
            label: 'Evaluar en Práctica',
            description: 'Configura la obra o toma en el evaluador pedagógico.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'evaluate_pitch_only',
              label: 'Evaluar solo afinación',
              description:
                  'Desactiva la penalización rítmica durante la sesión.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.tunerReference:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (kind) => kind == StudioDragPayloadKind.tuningPreset
              ? const _ActionSpec(
                  actionId: 'apply_tuning_preset',
                  label: 'Aplicar afinación y referencia Hz',
                  description: 'Actualiza el temperamento y A4 en el afinador.',
                )
              : const _ActionSpec(
                  actionId: 'analyze_tuner_reference',
                  label: 'Detectar referencia de afinación',
                  description:
                      'Estima la frecuencia base A4 a partir del audio o tema.',
                ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'apply_temperament_only',
              label: 'Aplicar solo temperamento',
              description: 'Mantiene la frecuencia A4 actual del estudio.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.harmonicDrone:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.scoreFile,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'tune_harmonic_drone',
            label: 'Sintonizar Drone Armónico',
            description: 'Ajusta la tónica y referencia del generador drone.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'layer_harmonic_drone',
              label: 'Superponer armónico',
              description:
                  'Añade una voz adicional al drone sin apagar la actual.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.acousticLab:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.scoreFile,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'analyze_acoustic_lab',
            label: 'Analizar en Laboratorio Acústico',
            description: 'Inspecciona espectro, armónicos y centroide.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'compare_acoustic_spectrum',
              label: 'Comparar con espectro actual',
              description: 'Superpone la curva espectral como referencia A/B.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.chordAnalyzer:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'analyze_chords',
            label: 'Analizar progresión de acordes',
            description: 'Detecta acordes, inversiones y tonalidad.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_chord_progression',
              label: 'Anexar al cuaderno armónico',
              description: 'Agrega los acordes detectados al análisis vigente.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.metronomeBpm:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.tuningPreset,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'sync_metronome_bpm',
            label: 'Sincronizar BPM en Metrónomo',
            description: 'Ajusta el reloj maestro y compás del metrónomo.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'sync_metronome_half_time',
              label: 'Sincronizar a medio tiempo',
              description: 'Ajusta el metrónomo a la mitad del BPM detectado.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.modularRack:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.rackTool,
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.projectBundle,
          },
          primaryForKind: (kind) {
            switch (kind) {
              case StudioDragPayloadKind.rackTool:
                return const _ActionSpec(
                  actionId: 'insert_rack_module',
                  label: 'Insertar módulo en Rack Modular',
                  description: 'Añade la herramienta al bastidor modular.',
                );
              case StudioDragPayloadKind.projectBundle:
                return const _ActionSpec(
                  actionId: 'load_rack_bundle',
                  label: 'Cargar escena en Rack Modular',
                  description:
                      'Restaura los módulos y conexiones del proyecto.',
                );
              case StudioDragPayloadKind.tuningPreset:
                return const _ActionSpec(
                  actionId: 'apply_rack_preset',
                  label: 'Aplicar preset al Rack Modular',
                  description:
                      'Propaga la afinación a los módulos compatibles.',
                );
              case StudioDragPayloadKind.audioFile:
              case StudioDragPayloadKind.mediaClip:
              default:
                return const _ActionSpec(
                  actionId: 'create_rack_audio_module',
                  label: 'Crear módulo reproductor en Rack',
                  description: 'Instancia un reproductor modular con el audio.',
                );
            }
          },
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_rack_chain',
              label: 'Anexar a cadena de señal',
              description: 'Conecta el módulo automáticamente al último nodo.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.dockingWorkspace:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.dockPanel,
            StudioDragPayloadKind.rackTool,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'dock_workspace_panel',
            label: 'Acoplar panel en Workspace',
            description:
                'Integra el panel en el layout de ventanas acoplables.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'float_workspace_panel',
              label: 'Abrir como panel flotante',
              description: 'Desacopla el panel en una ventana flotante.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.quickActionDock:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.rackTool,
            StudioDragPayloadKind.dockPanel,
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.djBlueprint,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'pin_quick_action',
            label: 'Fijar en Quick Action Dock',
            description: 'Añade un acceso directo permanente en el dock.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'replace_quick_action',
              label: 'Reemplazar ranura activa',
              description: 'Sustituye el acceso rápido bajo el cursor.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.mediaVaultTimeline:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'insert_timeline_clip',
            label: 'Insertar en Línea de Tiempo',
            description:
                'Coloca el clip en la pista seleccionada del Timeline.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_timeline_clip',
              label: 'Anexar al final de la pista',
              description: 'Añade el clip justo al terminar el último bloque.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
            _ActionSpec(
              actionId: 'insert_timeline_new_track',
              label: 'Insertar en nueva pista',
              description: 'Crea una pista paralela dedicada para este clip.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.navigationTreeFolder:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.djBlueprint,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.projectBundle,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'move_to_folder',
            label: 'Mover a carpeta',
            description: 'Mueve el recurso dentro de la carpeta del proyecto.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'copy_to_folder',
              label: 'Copiar en carpeta',
              description:
                  'Duplica el recurso manteniendo el original intacto.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.guidedLessons:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.tuningPreset,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'start_guided_lesson',
            label: 'Iniciar Lección Guiada',
            description: 'Abre el material en modo estudio paso a paso.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'queue_guided_lesson',
              label: 'Añadir a cola de estudio',
              description: 'Programa el material para la siguiente sesión.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.earTraining:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.audioFile,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'start_ear_training',
            label: 'Entrenar oído con material',
            description: 'Genera intervalos y dictados basados en el elemento.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'start_blind_ear_training',
              label: 'Dictado a ciegas',
              description:
                  'Oculta nombres de notas y partitura durante el reto.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );

      case StudioDropTargetZone.harmonicTutor:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.tuningPreset,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'open_harmonic_tutor',
            label: 'Abrir en Tutor Armónico',
            description: 'Configura entonación justa y referencias armónicas.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'practice_harmonic_cadences',
              label: 'Practicar cadencias derivadas',
              description:
                  'Extrae cadencias clave para práctica vocal/instrumental.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.exerciseGenerator:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.tuningPreset,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'generate_exercises',
            label: 'Generar ejercicios técnicos',
            description: 'Crea estudios y variaciones derivados del material.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_exercise_variation',
              label: 'Anexar variación al bloque',
              description: 'Añade el ejercicio generado a la rutina actual.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
          transcodesCompressedAudio: false,
        );

      case StudioDropTargetZone.ensembleStudio:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.mediaClip,
            StudioDragPayloadKind.projectBundle,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'load_ensemble_studio',
            label: 'Cargar en Estudio de Ensamble',
            description: 'Abre la obra multipista en el mezclador de ensamble.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'append_ensemble_part',
              label: 'Añadir como nueva voz/pista',
              description:
                  'Suma el elemento como pista adicional del ensamble.',
              triggerModifier: StudioDropModifier.shiftAppend,
            ),
          ],
        );

      case StudioDropTargetZone.shellWorkspace:
        return _ZoneRule(
          supportedKinds: const <StudioDragPayloadKind>{
            StudioDragPayloadKind.projectBundle,
            StudioDragPayloadKind.scoreFile,
            StudioDragPayloadKind.audioFile,
            StudioDragPayloadKind.alexandriaSong,
            StudioDragPayloadKind.djBlueprint,
            StudioDragPayloadKind.dockPanel,
            StudioDragPayloadKind.rackTool,
          },
          primaryForKind: (_) => const _ActionSpec(
            actionId: 'open_in_shell_workspace',
            label: 'Abrir en espacio de trabajo',
            description: 'Abre el recurso en el módulo apropiado del estudio.',
          ),
          secondaryActions: const <_ActionSpec>[
            _ActionSpec(
              actionId: 'open_in_new_workspace_view',
              label: 'Abrir en nueva vista',
              description: 'Abre el recurso sin reemplazar la vista actual.',
              triggerModifier: StudioDropModifier.altSecondary,
            ),
          ],
        );
    }
  }

  String _kindLabelEs(StudioDragPayloadKind kind) {
    switch (kind) {
      case StudioDragPayloadKind.audioFile:
        return 'archivo de audio';
      case StudioDragPayloadKind.scoreFile:
        return 'partitura';
      case StudioDragPayloadKind.alexandriaSong:
        return 'obra de Alejandría';
      case StudioDragPayloadKind.tuningPreset:
        return 'preset de afinación';
      case StudioDragPayloadKind.rackTool:
        return 'herramienta del Rack';
      case StudioDragPayloadKind.djBlueprint:
        return 'blueprint de consola DJ';
      case StudioDragPayloadKind.dockPanel:
        return 'panel acoplable';
      case StudioDragPayloadKind.mediaClip:
        return 'clip multimedia';
      case StudioDragPayloadKind.projectBundle:
        return 'paquete de proyecto (.tunner)';
      case StudioDragPayloadKind.multiItemBatch:
        return 'lote de múltiples elementos';
    }
  }
}
