part of 'blind_ear_trainer_modal.dart';

extension _TrainerViews on _BlindEarTrainerModalState {
  Widget _buildTrainerContent(BuildContext context, StudioDesignTokens tokens) {
    final legacyPalette = widget.viewModel.currentPalette;
    final q = _question;
    final dropDescriptor = StudioDropTargetDescriptor(
      targetId: BlindEarTrainerModal.dropTargetId,
      zone: StudioDropTargetZone.earTraining,
      label: 'Entrenamiento Auditivo',
      acceptedKinds: const <StudioDragPayloadKind>{
        StudioDragPayloadKind.scoreFile,
        StudioDragPayloadKind.alexandriaSong,
        StudioDragPayloadKind.audioFile,
        StudioDragPayloadKind.tuningPreset,
      },
    );

    return StudioDropZoneOverlay(
      descriptor: dropDescriptor,
      router: widget.dropRouter,
      sessionController: widget.dragSessionController,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      onDrop: _handleDrop,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Container(
          height: MediaQuery.of(context).size.height * 0.90,
          decoration: BoxDecoration(
            color: tokens.canvasBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: tokens.borderHairline, width: 1.2),
          ),
          child: Column(
            children: [
              // Barra de arrastre superior
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderHairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Cabecera con título, métricas y botón de ayuda contextual
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: tokens.elevatedSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: StudioIcon(
                        StudioIconId.audioHeadphones,
                        color: tokens.accentPrimary,
                        size: 20,
                        tintCustomAsset: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'ENTRENADOR A CIEGAS',
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              const SizedBox(width: 6),
                              ContextualHelpBadge(
                                toolId: 'ear_trainer',
                                palette: legacyPalette,
                                size: 16,
                              ),
                            ],
                          ),
                          Text(
                            'Discriminación de Intervalos sin Apoyo Visual',
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        _note2Timer?.cancel();
                        _stopTimer?.cancel();
                        unawaited(widget.viewModel.stopReferenceTone());
                        _updateView(() => _isPlayingAudio = false);
                        unawaited(
                          showDialog<void>(
                            context: context,
                            builder: (_) => HarmonicEarPractice(
                              viewModel: widget.viewModel,
                            ),
                          ),
                        );
                      },
                      child: const Text('Acordes'),
                    ),
                    // Botón Cerrar
                    IconButton(
                      icon: StudioIcon(
                        StudioIconId.uiCloseConfirm,
                        size: 18,
                        color: tokens.textSecondary,
                        tintCustomAsset: true,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),

              Divider(height: 1, color: tokens.borderSubtle),

              // Panel de estadísticas de racha y puntuación
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    _buildStatBadge(
                      'RACHA',
                      '${_engine.currentStreak}',
                      tokens.accentPrimary,
                      tokens,
                    ),
                    const SizedBox(width: 8),
                    _buildStatBadge(
                      'PUNTAJE',
                      '${_engine.totalScore}',
                      tokens.accentSuccess,
                      tokens,
                    ),
                    const SizedBox(width: 8),
                    _buildStatBadge(
                      'PRECISIÓN',
                      '${_engine.accuracyPercentage.toStringAsFixed(0)}%',
                      tokens.accentSecondary,
                      tokens,
                    ),
                    const Spacer(),
                    // Interruptor Modo a Ciegas
                    InkWell(
                      key: const Key('btn_toggle_blind_mode'),
                      onTap: () {
                        _updateView(() {
                          _isBlindModeActive = !_isBlindModeActive;
                        });
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _isBlindModeActive
                              ? tokens.elevatedSurface
                              : tokens.panelBackground,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _isBlindModeActive
                                ? tokens.accentPrimary
                                : tokens.borderHairline,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StudioIcon(
                              StudioIconId.uiLock,
                              color: _isBlindModeActive
                                  ? tokens.accentPrimary
                                  : tokens.textMuted,
                              size: 14,
                              tintCustomAsset: true,
                              fallbackOverride: _isBlindModeActive
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isBlindModeActive
                                  ? 'Modo a Ciegas'
                                  : 'Modo Visible',
                              style: TextStyle(
                                color: _isBlindModeActive
                                    ? tokens.accentPrimary
                                    : tokens.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Contenedor principal scrollable
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: [
                      if (_droppedWorkTitle != null) ...[
                        Container(
                          key: const Key('ear_training_dropped_work_banner'),
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: tokens.accentPrimary.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              StudioIcon(
                                StudioIconId.moduleScoreSheet,
                                size: 16,
                                color: tokens.accentPrimary,
                                tintCustomAsset: true,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Obra en Ebbinghaus: $_droppedWorkTitle ($_extractedIntervalsCount intervalos)',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      _buildStimulusView(tokens, q),
                      const SizedBox(height: 12),

                      // Modo Responder Cantando / Tocando (Microfono)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('btn_sung_response_mode'),
                              onPressed: _toggleSungResponseMode,
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: _isSungResponseMode
                                      ? tokens.accentPrimary
                                      : tokens.borderHairline,
                                ),
                              ),
                              icon: StudioIcon(
                                _isSungResponseMode
                                    ? StudioIconId.audioMicOn
                                    : StudioIconId.audioMicOff,
                                size: 16,
                                color: _isSungResponseMode
                                    ? tokens.accentPrimary
                                    : tokens.textMuted,
                                tintCustomAsset: true,
                              ),
                              label: Text(
                                _isSungResponseMode
                                    ? 'Modo Microfono Activo (${widget.viewModel.frequency > 20 ? "${widget.viewModel.frequency.toStringAsFixed(1)} Hz" : "escuchando..."})'
                                    : 'Responder Cantando / Tocando (Micrófono)',
                                style: TextStyle(
                                  color: _isSungResponseMode
                                      ? tokens.accentPrimary
                                      : tokens.textPrimary,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                          if (_isSungResponseMode && _lastResult == null) ...[
                            const SizedBox(width: 8),
                            ElevatedButton(
                              key: const Key('btn_submit_sung_tone'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: tokens.accentPrimary,
                                foregroundColor: tokens.textOnAccent,
                              ),
                              onPressed:
                                  (widget.viewModel.frequency > 20.0 ||
                                      _lastDetectedSungFrequency > 20.0)
                                  ? () => _submitSungTone(
                                      widget.viewModel.frequency > 20.0
                                          ? widget.viewModel.frequency
                                          : _lastDetectedSungFrequency,
                                    )
                                  : null,
                              child: const Text(
                                'Evaluar',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 16),

                      if (q != null) _buildOptionsView(tokens, q),
                      const SizedBox(height: 12),

                      // Tarjeta compacta de Sincronización Ebbinghaus
                      _buildEbbinghausSyncCard(tokens),

                      // Resultado y botón siguiente
                      if (_lastResult != null) ...[
                        Container(
                          key: const Key('ear_trainer_result_banner'),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: _lastResult!.isCorrect
                                ? tokens.accentSuccess.withValues(alpha: 0.14)
                                : tokens.accentDanger.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _lastResult!.isCorrect
                                  ? tokens.accentSuccess
                                  : tokens.accentDanger,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  StudioIcon(
                                    StudioIconId.uiCloseConfirm,
                                    color: _lastResult!.isCorrect
                                        ? tokens.accentSuccess
                                        : tokens.accentDanger,
                                    size: 18,
                                    tintCustomAsset: true,
                                    fallbackOverride: _lastResult!.isCorrect
                                        ? Icons.check_circle
                                        : Icons.cancel,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _lastResult!.isCorrect
                                        ? '¡CORRECTO!'
                                        : 'RESPUESTA INCORRECTA',
                                    style: TextStyle(
                                      color: _lastResult!.isCorrect
                                          ? tokens.accentSuccess
                                          : tokens.accentDanger,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.inputSurface,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Text(
                                      'Grado ${_lastResult!.grade.letter}',
                                      style: TextStyle(
                                        color: tokens.textPrimary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _lastResult!.feedbackMessage,
                                style: TextStyle(
                                  color: tokens.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                key: const Key('btn_next_question'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: tokens.accentPrimary,
                                  foregroundColor: tokens.textOnAccent,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: _generateNextQuestion,
                                icon: StudioIcon(
                                  StudioIconId.transportForward,
                                  size: 16,
                                  color: tokens.textOnAccent,
                                  tintCustomAsset: true,
                                ),
                                label: const Text(
                                  'SIGUIENTE EJERCICIO [ENTER]',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
