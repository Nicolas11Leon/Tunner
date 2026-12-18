part of 'score_editor_modal.dart';

extension _ScoreEditorExportControls on _ScoreEditorModalState {
  List<Widget> _exportControls(
    TunerViewModel vm,
    TunnerThemePalette palette,
  ) => [
    const SizedBox(height: 18),

    // 5. Sección de Exportación Canónica Universal
    Text(
      "EXPORTACIÓN UNIVERSAL",
      style: TextStyle(
        color: palette.textMutedColor,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.1,
      ),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('export_musicxml_btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.textColor,
              side: BorderSide(
                color: palette.primaryAccent.withValues(alpha: 0.4),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const StudioIcon(
              StudioIconId.toolTerminal,
              size: 18,
              tintCustomAsset: true,
            ),
            label: const Text(
              "MusicXML",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
            onPressed: () async {
              final xml = vm.exportActiveScoreToMusicXml();
              await _exportScoreToFile(
                vm: vm,
                extension: 'musicxml',
                bytes: Uint8List.fromList(utf8.encode(xml)),
                clipboardText: xml,
                buildMessage: (savedPath) => savedPath.isNotEmpty
                    ? "Partitura copiada en formato MusicXML estándar ($savedPath)"
                    : "Partitura copiada en formato MusicXML estándar",
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('export_mxl_btn'),
            icon: const Icon(Icons.archive_outlined, size: 18),
            label: const Text('MXL'),
            onPressed: () async {
              await _exportScoreToFile(
                vm: vm,
                extension: 'mxl',
                bytes: vm.exportActiveScoreToMxl(),
                buildMessage: (path) => 'Partitura MXL exportada: $path',
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('export_midi_btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.textColor,
              side: BorderSide(
                color: palette.secondaryAccent.withValues(alpha: 0.4),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const StudioIcon(
              StudioIconId.modulePianoRoll,
              size: 18,
              tintCustomAsset: true,
            ),
            label: const Text(
              "MIDI (SMF)",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
            onPressed: () async {
              final midiBytes = vm.exportActiveScoreToMidi();
              await _exportScoreToFile(
                vm: vm,
                extension: 'mid',
                bytes: midiBytes,
                buildMessage: (savedPath) => savedPath.isNotEmpty
                    ? "Archivo MIDI exportado (${midiBytes.length} bytes generados) en $savedPath"
                    : "Archivo MIDI exportado (${midiBytes.length} bytes generados)",
              );
            },
          ),
        ),
      ],
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('export_abc_btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.textColor,
              side: BorderSide(
                color: palette.primaryAccent.withValues(alpha: 0.4),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const StudioIcon(
              StudioIconId.fileMusicXmlMidi,
              size: 18,
              tintCustomAsset: true,
            ),
            label: const Text(
              "ABC Notation",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
            onPressed: () async {
              final abc = vm.exportActiveScoreToAbc();
              await _exportScoreToFile(
                vm: vm,
                extension: 'abc',
                bytes: Uint8List.fromList(utf8.encode(abc)),
                clipboardText: abc,
                buildMessage: (savedPath) => savedPath.isNotEmpty
                    ? "Partitura copiada en formato ABC Notation ($savedPath)"
                    : "Partitura copiada en formato ABC Notation",
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('export_pdf_btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.textColor,
              side: BorderSide(
                color: palette.secondaryAccent.withValues(alpha: 0.4),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const StudioIcon(
              StudioIconId.fileExportPdf,
              size: 18,
              tintCustomAsset: true,
            ),
            label: const Text(
              "PDF Imprimible",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
            onPressed: () async {
              final pdfBytes = await vm.exportActiveScoreToPdfAsync();
              if (!mounted) return;
              final sizeKb = (pdfBytes.length / 1024).toStringAsFixed(1);
              await _exportScoreToFile(
                vm: vm,
                extension: 'pdf',
                bytes: pdfBytes,
                buildMessage: (savedPath) => savedPath.isNotEmpty
                    ? "Partitura exportada a PDF vectorial ($sizeKb KB) en $savedPath"
                    : "Partitura exportada a PDF vectorial ($sizeKb KB)",
              );
            },
          ),
        ),
      ],
    ),
  ];
}
