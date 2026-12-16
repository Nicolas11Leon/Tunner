part of 'dj_console_modal.dart';

extension _DjConsoleModalMixer on _DjConsoleModalState {
  Widget _buildMixerCenter(DjConsoleViewModel vm) {
    final palette = widget.palette;

    return Material(
      color: palette.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: palette.staffLinesColor.withValues(alpha: 0.15),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(
              'MEZCLADOR DUAL CLUB',
              style: TextStyle(
                color: palette.textColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 10),

            // Tiras de Canales Verticales (CH A y CH B)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DjVerticalChannelStrip(
                  deckId: 'A',
                  deck: vm.deckA,
                  viewModel: vm,
                  accentColor: palette.primaryAccent,
                ),
                const SizedBox(width: 8),
                DjVerticalChannelStrip(
                  deckId: 'B',
                  deck: vm.deckB,
                  viewModel: vm,
                  accentColor: palette.secondaryAccent,
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Master Volume
            Row(
              children: [
                StudioIcon(
                  StudioIconId.audioVolumeOn,
                  size: 16,
                  color: palette.textColor,
                  tintCustomAsset: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      activeTrackColor: palette.primaryAccent,
                      inactiveTrackColor: Colors.white12,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                    ),
                    child: Slider(
                      value: vm.masterVolume,
                      min: 0.0,
                      max: 1.5,
                      activeColor: palette.primaryAccent,
                      onChanged: (val) => vm.setMasterVolume(val),
                    ),
                  ),
                ),
                Text(
                  '${(vm.masterVolume * 100).toInt()}%',
                  style: TextStyle(
                    color: palette.textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCrossfaderSection(DjConsoleViewModel vm) {
    final palette = widget.palette;
    final xfader = vm.crossfader;

    return Material(
      color: palette.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: palette.staffLinesColor.withValues(alpha: 0.15),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'CROSSFADER',
                  style: TextStyle(
                    color: palette.textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                // Curve selector
                DropdownButton<CrossfaderCurve>(
                  value: xfader.curve,
                  dropdownColor: palette.cardBackground,
                  style: TextStyle(color: palette.textColor, fontSize: 11),
                  underline: const SizedBox(),
                  onChanged: (c) {
                    if (c != null) vm.setCrossfaderCurve(c);
                  },
                  items: const [
                    DropdownMenuItem(
                      value: CrossfaderCurve.equalPower,
                      child: Text('Potencia Constante (Suave)'),
                    ),
                    DropdownMenuItem(
                      value: CrossfaderCurve.linear,
                      child: Text('Lineal'),
                    ),
                    DropdownMenuItem(
                      value: CrossfaderCurve.fastCut,
                      child: Text('Fast Cut (Scratch)'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Horizontal crossfader slider
            Row(
              children: [
                TextButton(
                  key: const Key('xfader_hard_left_btn'),
                  onPressed: () => vm.setCrossfaderPosition(-1.0),
                  child: Text(
                    'DECK A',
                    style: TextStyle(
                      color: palette.primaryAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                Expanded(
                  child: Slider(
                    key: const Key('crossfader_slider'),
                    value: xfader.position.clamp(-1.0, 1.0),
                    min: -1.0,
                    max: 1.0,
                    activeColor: palette.primaryAccent,
                    inactiveColor: Colors.white12,
                    onChanged: (val) => vm.setCrossfaderPosition(val),
                  ),
                ),
                TextButton(
                  key: const Key('xfader_hard_right_btn'),
                  onPressed: () => vm.setCrossfaderPosition(1.0),
                  child: Text(
                    'DECK B',
                    style: TextStyle(
                      color: palette.secondaryAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),

            Center(
              child: OutlinedButton(
                key: const Key('xfader_center_btn'),
                onPressed: () => vm.setCrossfaderPosition(0.0),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: palette.staffLinesColor.withValues(alpha: 0.3),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  minimumSize: const Size(60, 26),
                ),
                child: Text(
                  'CENTRO (0.0)',
                  style: TextStyle(color: palette.textColor, fontSize: 10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
