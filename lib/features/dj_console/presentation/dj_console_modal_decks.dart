part of 'dj_console_modal.dart';

extension _DjConsoleModalDecks on _DjConsoleModalState {
  Widget _buildGamepadSimulatorBar(
    DjConsoleViewModel vm,
    TunnerThemePalette palette,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.panelBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StudioIcon(
                StudioIconId.uiAutomations,
                color: tokens.accentPrimary,
                size: 16,
                tintCustomAsset: true,
              ),
              const SizedBox(width: 6),
              Text(
                'SIMULADOR DE MANDO (Xbox / PlayStation)',
                style: TextStyle(
                  color: palette.textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              Text(
                'Toca para probar respuestas del mando',
                style: TextStyle(color: palette.textMutedColor, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildGamepadTestChip(vm, 'Xbox_A', 'A (Play A)', Colors.green),
                _buildGamepadTestChip(vm, 'Xbox_X', 'X (Cue A)', Colors.blue),
                _buildGamepadTestChip(vm, 'Xbox_B', 'B (Play B)', Colors.red),
                _buildGamepadTestChip(vm, 'Xbox_Y', 'Y (Cue B)', Colors.amber),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_LB',
                  'LB (Sync A)',
                  Colors.cyan,
                ),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_RB',
                  'RB (Sync B)',
                  Colors.cyan,
                ),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_LT',
                  'LT (Filter A)',
                  Colors.orange,
                ),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_RT',
                  'RT (Filter B)',
                  Colors.orange,
                ),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_LS',
                  'LS (Snap A)',
                  Colors.purple,
                ),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_RS',
                  'RS (Snap B)',
                  Colors.purple,
                ),
                _buildGamepadTestChip(
                  vm,
                  'Xbox_Select',
                  'Select (Center)',
                  Colors.grey,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGamepadTestChip(
    DjConsoleViewModel vm,
    String token,
    String label,
    Color color,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    return Padding(
      padding: const EdgeInsets.only(right: 6.0),
      child: ActionChip(
        key: Key('gamepad_chip_$token'),
        label: Text(
          label,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
        ),
        backgroundColor: tokens.elevatedSurface,
        side: BorderSide(color: color.withAlpha(160)),
        labelStyle: TextStyle(color: color),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        onPressed: () {
          vm.injectGamepadInput(token, isDown: true);
        },
      ),
    );
  }

  Widget _buildDeckCard(
    DjDeckEntity deck,
    String deckId,
    Color accentColor,
    double rotationAngle,
  ) {
    final tokens = StudioThemeScope.tokensOf(context);
    final palette = widget.palette;
    final vm = widget.viewModel;
    final fx = deckId == 'A' ? vm.fxA : vm.fxB;

    return Material(
      color: palette.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: deck.isPlaying
              ? accentColor.withValues(alpha: 0.5)
              : palette.staffLinesColor.withValues(alpha: 0.15),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Track Info & BPM
            Row(
              children: [
                StudioModularPlugWidget(
                  plug: deckId == 'A'
                      ? _patchbayBridge.deckAPlug
                      : _patchbayBridge.deckBPlug,
                  routingService: _patchbayBridge.routingService,
                  size: 26,
                  showLabel: false,
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: accentColor),
                  ),
                  child: Text(
                    'DECK $deckId',
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deck.trackTitle,
                        style: TextStyle(
                          color: palette.textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${deck.effectiveBpm.toStringAsFixed(1)} BPM (${deck.pitchPercentage >= 0 ? "+" : ""}${deck.pitchPercentage.toStringAsFixed(1)}%)',
                        style: TextStyle(
                          color: palette.textMutedColor,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Editar beatgrid',
                  onPressed: () => showDjBeatGridEditor(context, vm, deckId),
                  icon: const StudioIcon(StudioIconId.uiAutomations, size: 18),
                ),
                OutlinedButton(
                  key: Key('deck_${deckId}_sync_btn'),
                  onPressed: () => vm.syncBpm(deckId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: deck.isSyncActive
                        ? Colors.black
                        : accentColor,
                    backgroundColor: deck.isSyncActive
                        ? accentColor
                        : Colors.transparent,
                    side: BorderSide(color: accentColor),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: const Size(48, 28),
                  ),
                  child: const Text(
                    'SYNC',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            Row(
              children: [
                DjQuantizeButton(viewModel: vm, deck: deck),
                const SizedBox(width: 6),
                DjSlipModeButton(
                  key: Key('deck_${deckId}_modal_slip_btn'),
                  isSlipModeActive: deck.isSlipModeActive,
                  activeColor: Colors.amber,
                  onPressed: () => vm.toggleSlipMode(deckId),
                ),
              ],
            ),

            // Stem & Beat Tracking Ingestion Button
            OutlinedButton.icon(
              key: Key('deck_${deckId}_load_stem_btn'),
              icon: const StudioIcon(
                StudioIconId.moduleSpectrogram,
                size: 14,
                tintCustomAsset: true,
              ),
              label: const Text(
                'Cargar Pista / Stem de Estudio',
                style: TextStyle(fontSize: 10),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: accentColor.withValues(alpha: 0.3)),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 28),
              ),
              onPressed: () => DjTrackLoaderModal.show(
                context,
                deckId: deckId,
                viewModel: vm,
              ),
            ),
            const SizedBox(height: 6),

            // Vector Jog Wheel
            Center(
              child: VectorJogWheel(
                deckLabel: deckId,
                accentColor: accentColor,
                isPlaying: deck.isPlaying,
                rotationAngle: rotationAngle,
                jogMode: vm.jogMode,
                isSlipModeActive: deck.isSlipModeActive,
                slipRotationAngle: deck.slipBeatAngle,
                onTouchStart: () => vm.beginJogTouch(deckId),
                onTouchEnd: (vel) =>
                    vm.endJogTouch(deckId, angularVelocity: vel),
                onScratchStart: () => vm.beginScratch(deckId),
                onScratch: (delta) => vm.scratchDeck(deckId, delta),
                onScratchEnd: () => vm.endScratch(deckId),
                onTap: () => vm.togglePlay(deckId),
              ),
            ),
            const SizedBox(height: 6),

            // Pitch Slider Controls (-8% to +8%)
            Row(
              children: [
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiAddRemove,
                    size: 16,
                    color: palette.textColor,
                    tintCustomAsset: true,
                  ),
                  onPressed: () => vm.adjustPitch(deckId, -0.005),
                ),
                Expanded(
                  child: Slider(
                    value: deck.pitchMultiplier.clamp(0.92, 1.08),
                    min: 0.92,
                    max: 1.08,
                    activeColor: accentColor,
                    inactiveColor: Colors.white10,
                    onChanged: (val) =>
                        vm.adjustPitch(deckId, val - deck.pitchMultiplier),
                  ),
                ),
                IconButton(
                  icon: StudioIcon(
                    StudioIconId.uiAddRemove,
                    size: 16,
                    color: palette.textColor,
                    tintCustomAsset: true,
                  ),
                  onPressed: () => vm.adjustPitch(deckId, 0.005),
                ),
                TextButton(
                  onPressed: () => vm.resetPitch(deckId),
                  child: Text(
                    '0%',
                    style: TextStyle(
                      color: palette.textMutedColor,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),

            // Transport Buttons (Cue & Play)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    key: Key('deck_${deckId}_cue_btn'),
                    onPressed: () => vm.triggerCue(deckId),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber.shade800,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'CUE',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    key: Key('deck_${deckId}_play_btn'),
                    onPressed: () => vm.togglePlay(deckId),
                    icon: StudioIcon(
                      deck.isPlaying
                          ? StudioIconId.transportPause
                          : StudioIconId.transportPlay,
                      tintCustomAsset: true,
                    ),
                    label: Text(
                      deck.isPlaying ? 'PAUSE' : 'PLAY',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: deck.isPlaying
                          ? Colors.green.shade700
                          : accentColor,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // 4 Hot Cues
            Text(
              'HOT CUES',
              style: TextStyle(
                color: palette.textMutedColor,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 4),
            DjHotCuePadGrid(
              deckId: deckId,
              deck: deck,
              accentColor: accentColor,
              inactiveTextColor: palette.textMutedColor,
              inactiveBorderColor: palette.staffLinesColor.withValues(
                alpha: 0.2,
              ),
              verticalPadding: 8,
              fontSize: 11,
              compactMinimumSize: false,
              onTriggerHotCue: (idx) => vm.triggerHotCue(deckId, idx),
              onBeginHotCueHold: (idx) => vm.beginHotCueHold(deckId, idx),
              onEndHotCueHold: (idx) => vm.endHotCueHold(deckId, idx),
              onClearHotCue: (idx) => vm.clearHotCue(deckId, idx),
              onEditHotCue: (idx, style) =>
                  vm.setHotCueStyle(deckId, idx, style),
            ),
            const SizedBox(height: 6),

            // Performance FX: Bipolar Filter Sweep
            Text(
              'FILTRO BIPOLAR (LPF <-> FLAT <-> HPF)',
              style: TextStyle(
                color: palette.textMutedColor,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            Row(
              children: [
                Text(
                  'LPF',
                  style: TextStyle(color: palette.textMutedColor, fontSize: 9),
                ),
                Expanded(
                  child: Slider(
                    key: Key('deck_${deckId}_filter_slider'),
                    value: fx.filterPosition.clamp(-1.0, 1.0),
                    min: -1.0,
                    max: 1.0,
                    activeColor: fx.filterPosition == 0.0
                        ? Colors.grey
                        : (fx.filterPosition < 0
                              ? Colors.blueAccent
                              : Colors.redAccent),
                    onChanged: (val) => vm.setChannelFilter(deckId, val),
                  ),
                ),
                Text(
                  'HPF',
                  style: TextStyle(color: palette.textMutedColor, fontSize: 9),
                ),
                TextButton(
                  key: Key('deck_${deckId}_filter_reset_btn'),
                  onPressed: () => vm.setChannelFilter(deckId, 0.0),
                  child: Text(
                    'Reset',
                    style: TextStyle(
                      color: palette.textMutedColor,
                      fontSize: 9,
                    ),
                  ),
                ),
              ],
            ),

            // Performance FX: Beat-Synced Delay
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'DELAY SINCRONIZADO',
                  style: TextStyle(
                    color: palette.textMutedColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                ActionChip(
                  key: Key('deck_${deckId}_delay_toggle_chip'),
                  label: Text(
                    fx.isDelayActive ? 'ON' : 'OFF',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  backgroundColor: fx.isDelayActive
                      ? accentColor
                      : tokens.elevatedSurface,
                  labelStyle: TextStyle(
                    color: fx.isDelayActive
                        ? Colors.black
                        : palette.textMutedColor,
                  ),
                  onPressed: () => vm.toggleChannelDelay(deckId),
                ),
              ],
            ),
            if (fx.isDelayActive) ...[
              Row(
                children: [
                  Text(
                    'División:',
                    style: TextStyle(color: palette.textColor, fontSize: 10),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<DjDelayDivision>(
                    value: fx.delayDivision,
                    dropdownColor: palette.cardBackground,
                    style: TextStyle(color: palette.textColor, fontSize: 10),
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(
                        value: DjDelayDivision.halfBeat,
                        child: Text('1/2 Beat'),
                      ),
                      DropdownMenuItem(
                        value: DjDelayDivision.quarterBeat,
                        child: Text('1/4 Beat'),
                      ),
                      DropdownMenuItem(
                        value: DjDelayDivision.eighthBeat,
                        child: Text('1/8 Beat'),
                      ),
                      DropdownMenuItem(
                        value: DjDelayDivision.sixteenthBeat,
                        child: Text('1/16 Beat'),
                      ),
                    ],
                    onChanged: (div) {
                      if (div != null) vm.setChannelDelayDivision(deckId, div);
                    },
                  ),
                  const Spacer(),
                  Text(
                    'Fdbk: ${(fx.delayFeedback * 100).toInt()}%',
                    style: TextStyle(
                      color: palette.textMutedColor,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            DjBeatFxPanel(deckId: deckId, vm: vm, accentColor: accentColor),
          ],
        ),
      ),
    );
  }
}
