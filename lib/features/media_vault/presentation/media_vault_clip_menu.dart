import 'package:flutter/material.dart';

import '../domain/timeline_project_entity.dart';
import 'media_vault_viewmodel.dart';

enum _ClipAction { split, fades, mix, remove }

class MediaVaultClipMenu extends StatelessWidget {
  final TimelineClipEntity clip;
  final int playheadMs;
  final VoidCallback onSplit;
  final VoidCallback onRemove;
  final ValueChanged<ClipFadeEnvelope> onFades;
  final void Function(double, bool)? onMix;

  const MediaVaultClipMenu({
    super.key,
    required this.clip,
    required this.playheadMs,
    required this.onSplit,
    required this.onRemove,
    required this.onFades,
    this.onMix,
  });

  factory MediaVaultClipMenu.forTimeline({
    required TimelineClipEntity clip,
    required String trackId,
    required MediaVaultViewModel viewModel,
  }) => MediaVaultClipMenu(
    clip: clip,
    playheadMs: viewModel.playheadMs,
    onSplit: () => viewModel.splitClip(
      trackId: trackId,
      clipId: clip.clipId,
      atMs: viewModel.playheadMs,
    ),
    onRemove: () => viewModel.removeClip(trackId: trackId, clipId: clip.clipId),
    onMix: (gain, inverted) => viewModel.setClipMix(
      trackId: trackId,
      clipId: clip.clipId,
      gain: gain,
      polarityInverted: inverted,
    ),
    onFades: (fades) => viewModel.setClipFades(
      trackId: trackId,
      clipId: clip.clipId,
      fades: fades,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_ClipAction>(
      tooltip: 'Editar clip',
      icon: const Icon(Icons.more_vert, size: 18),
      padding: EdgeInsets.zero,
      onSelected: (action) async {
        switch (action) {
          case _ClipAction.split:
            onSplit();
          case _ClipAction.remove:
            onRemove();
          case _ClipAction.mix:
            final mix = await showDialog<(double, bool)>(
              context: context,
              builder: (_) => _ClipMixDialog(clip: clip),
            );
            if (mix != null) onMix?.call(mix.$1, mix.$2);
          case _ClipAction.fades:
            final fades = await showDialog<ClipFadeEnvelope>(
              context: context,
              builder: (_) => _FadeDialog(clip: clip),
            );
            if (fades != null) onFades(fades);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _ClipAction.split,
          enabled: playheadMs > clip.startMs && playheadMs < clip.endMs,
          child: const Text('Cortar en el cabezal'),
        ),
        const PopupMenuItem(
          value: _ClipAction.fades,
          child: Text('Editar fundidos'),
        ),
        if (onMix != null)
          const PopupMenuItem(
            value: _ClipAction.mix,
            child: Text('Ganancia y polaridad'),
          ),
        const PopupMenuItem(
          value: _ClipAction.remove,
          child: Text('Eliminar clip'),
        ),
      ],
    );
  }
}

class _FadeDialog extends StatefulWidget {
  final TimelineClipEntity clip;
  const _FadeDialog({required this.clip});

  @override
  State<_FadeDialog> createState() => _FadeDialogState();
}

class _FadeDialogState extends State<_FadeDialog> {
  late final TextEditingController _attack;
  late final TextEditingController _release;
  late ClipFadeCurve _inCurve;
  late ClipFadeCurve _outCurve;

  @override
  void initState() {
    super.initState();
    final fades = widget.clip.fades;
    _attack = TextEditingController(text: '${fades.fadeInMs}');
    _release = TextEditingController(text: '${fades.fadeOutMs}');
    _inCurve = fades.inCurve;
    _outCurve = fades.outCurve;
  }

  @override
  void dispose() {
    _attack.dispose();
    _release.dispose();
    super.dispose();
  }

  int _duration(TextEditingController controller) =>
      (int.tryParse(controller.text) ?? 0).clamp(0, widget.clip.durationMs);

  Widget _row(
    String label,
    TextEditingController controller,
    ClipFadeCurve curve,
    ValueChanged<ClipFadeCurve> onChanged,
  ) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: '$label (ms)'),
          ),
        ),
        DropdownButton<ClipFadeCurve>(
          value: curve,
          items: ClipFadeCurve.values
              .map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(
                    value == ClipFadeCurve.linear ? 'Lineal' : 'Exponencial',
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) onChanged(value);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Fundidos del clip'),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(
            'Entrada',
            _attack,
            _inCurve,
            (v) => setState(() => _inCurve = v),
          ),
          _row(
            'Salida',
            _release,
            _outCurve,
            (v) => setState(() => _outCurve = v),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(
          context,
          ClipFadeEnvelope(
            fadeInMs: _duration(_attack),
            fadeOutMs: _duration(_release),
            inCurve: _inCurve,
            outCurve: _outCurve,
          ),
        ),
        child: const Text('Guardar'),
      ),
    ],
  );
}

class _ClipMixDialog extends StatefulWidget {
  final TimelineClipEntity clip;
  const _ClipMixDialog({required this.clip});

  @override
  State<_ClipMixDialog> createState() => _ClipMixDialogState();
}

class _ClipMixDialogState extends State<_ClipMixDialog> {
  late double gain = widget.clip.gain.isFinite
      ? widget.clip.gain.clamp(0.0, TimelineClipEntity.maxGain)
      : 1.0;
  late bool inverted = widget.clip.polarityInverted;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ganancia y polaridad'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Ganancia: ${(gain * 100).toStringAsFixed(0)} %'),
        Slider(
          value: gain,
          max: TimelineClipEntity.maxGain,
          onChanged: (value) => setState(() => gain = value),
        ),
        SwitchListTile(
          title: const Text('Invertir polaridad'),
          value: inverted,
          onChanged: (value) => setState(() => inverted = value),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, (gain, inverted)),
        child: const Text('Guardar'),
      ),
    ],
  );
}
