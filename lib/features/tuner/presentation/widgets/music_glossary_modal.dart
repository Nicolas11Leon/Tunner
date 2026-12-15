import '../../../../core/design_system/studio_design_system.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../tuner_viewmodel.dart';
import '../../../pedagogy/domain/music_glossary.dart';

class MusicGlossaryModal extends StatefulWidget {
  final TunerViewModel viewModel;
  const MusicGlossaryModal({super.key, required this.viewModel});

  static Future<void> show(BuildContext context, TunerViewModel viewModel) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => MusicGlossaryModal(viewModel: viewModel),
      );

  @override
  State<MusicGlossaryModal> createState() => _MusicGlossaryModalState();
}

class _MusicGlossaryModalState extends State<MusicGlossaryModal> {
  String _query = '';
  String? _playing;
  String? _error;
  Timer? _timer;
  final Map<String, Uint8List> _cache = {};

  Future<void> _play(MusicGlossaryEntry entry) async {
    if (_playing != null) return;
    setState(() {
      _playing = entry.term;
      _error = null;
    });
    try {
      final bytes =
          _cache[entry.term] ??
          await widget.viewModel.renderGlossaryExample(entry);
      if (!mounted) return;
      _cache[entry.term] = bytes;
      await widget.viewModel.playGlossaryAudio(bytes);
      if (!mounted) return;
      final duration = entry.tones
          .map((t) => t.startMs + t.durationMs)
          .reduce((a, b) => a > b ? a : b);
      _timer = Timer(Duration(milliseconds: duration), () {
        if (mounted) setState(() => _playing = null);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _playing = null;
          _error = 'No se pudo reproducir: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = MusicGlossary.search(_query);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Glosario musical',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Buscar término o categoría',
                      prefixIcon: StudioIcon(StudioIconId.uiSearch, size: 20),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  if (_error != null) Text(_error!),
                ],
              ),
            ),
            Expanded(
              child: entries.isEmpty
                  ? const Center(child: Text('Sin términos coincidentes.'))
                  : ListView.builder(
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return ListTile(
                          title: Text(entry.term),
                          subtitle: Text(
                            '${entry.category} · ${entry.definition}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Escuchar ejemplo de ${entry.term}',
                            onPressed: _playing == null
                                ? () => _play(entry)
                                : null,
                            icon: StudioIcon(
                              _playing == entry.term
                                  ? StudioIconId.audioVolumeOn
                                  : StudioIconId.transportPlay,
                              size: 20,
                            ),
                          ),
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
