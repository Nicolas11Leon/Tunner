/// Evento de ejemplo expresado en MIDI y milisegundos.
typedef GlossaryTone = ({int midi, int startMs, int durationMs});

class MusicGlossaryEntry {
  final String term;
  final String category;
  final String definition;
  final List<GlossaryTone> tones;

  const MusicGlossaryEntry(
    this.term,
    this.category,
    this.definition,
    this.tones,
  );
}

class MusicGlossary {
  const MusicGlossary._();

  static const _unison = (midi: 60, startMs: 0, durationMs: 500);
  static const _second = (midi: 62, startMs: 550, durationMs: 500);
  static const _third = (midi: 64, startMs: 550, durationMs: 500);
  static const _fifth = (midi: 67, startMs: 550, durationMs: 500);
  static const _chord = [
    _unison,
    (midi: 64, startMs: 0, durationMs: 500),
    (midi: 67, startMs: 0, durationMs: 500),
  ];
  static const _majorScale = [
    (midi: 60, startMs: 0, durationMs: 230),
    (midi: 62, startMs: 250, durationMs: 230),
    (midi: 64, startMs: 500, durationMs: 230),
    (midi: 65, startMs: 750, durationMs: 230),
    (midi: 67, startMs: 1000, durationMs: 230),
    (midi: 69, startMs: 1250, durationMs: 230),
    (midi: 71, startMs: 1500, durationMs: 230),
    (midi: 72, startMs: 1750, durationMs: 400),
  ];
  static const entries = <MusicGlossaryEntry>[
    MusicGlossaryEntry(
      'Unísono',
      'Intervalos',
      'Dos sonidos de la misma altura.',
      [_unison, (midi: 60, startMs: 550, durationMs: 500)],
    ),
    MusicGlossaryEntry(
      'Segunda mayor',
      'Intervalos',
      'Intervalo de dos semitonos.',
      [_unison, _second],
    ),
    MusicGlossaryEntry(
      'Tercera mayor',
      'Intervalos',
      'Intervalo de cuatro semitonos.',
      [_unison, _third],
    ),
    MusicGlossaryEntry(
      'Tercera menor',
      'Intervalos',
      'Intervalo de tres semitonos.',
      [_unison, (midi: 63, startMs: 550, durationMs: 500)],
    ),
    MusicGlossaryEntry(
      'Cuarta justa',
      'Intervalos',
      'Intervalo de cinco semitonos.',
      [_unison, (midi: 65, startMs: 550, durationMs: 500)],
    ),
    MusicGlossaryEntry(
      'Quinta justa',
      'Intervalos',
      'Intervalo de siete semitonos.',
      [_unison, _fifth],
    ),
    MusicGlossaryEntry('Octava', 'Intervalos', 'Intervalo de doce semitonos.', [
      _unison,
      (midi: 72, startMs: 550, durationMs: 500),
    ]),
    MusicGlossaryEntry(
      'Acorde mayor',
      'Armonía',
      'Tríada formada por una tercera mayor y una quinta justa sobre la raíz.',
      _chord,
    ),
    MusicGlossaryEntry(
      'Acorde menor',
      'Armonía',
      'Tríada con tercera menor y quinta justa.',
      [
        _unison,
        (midi: 63, startMs: 0, durationMs: 500),
        (midi: 67, startMs: 0, durationMs: 500),
      ],
    ),
    MusicGlossaryEntry(
      'Arpegio',
      'Armonía',
      'Notas de un acorde tocadas sucesivamente.',
      [_unison, _third, (midi: 67, startMs: 1100, durationMs: 500)],
    ),
    MusicGlossaryEntry(
      'Escala mayor',
      'Melodía',
      'Serie de tonos y semitonos con patrón T–T–S–T–T–T–S.',
      _majorScale,
    ),
    MusicGlossaryEntry(
      'Semitono',
      'Intervalos',
      'Distancia entre notas contiguas del sistema temperado.',
      [_unison, (midi: 61, startMs: 550, durationMs: 500)],
    ),
    MusicGlossaryEntry(
      'Tono',
      'Intervalos',
      'Dos semitonos en el sistema temperado.',
      [_unison, _second],
    ),
    MusicGlossaryEntry(
      'Pulso',
      'Ritmo',
      'Referencia temporal regular de la música.',
      [
        (midi: 72, startMs: 0, durationMs: 100),
        (midi: 72, startMs: 500, durationMs: 100),
        (midi: 72, startMs: 1000, durationMs: 100),
        (midi: 72, startMs: 1500, durationMs: 100),
      ],
    ),
    MusicGlossaryEntry(
      'Síncopa',
      'Ritmo',
      'Acento desplazado hacia una parte débil que se prolonga sobre el pulso fuerte.',
      [
        (midi: 60, startMs: 0, durationMs: 200),
        (midi: 64, startMs: 250, durationMs: 500),
        (midi: 67, startMs: 750, durationMs: 200),
        (midi: 60, startMs: 1000, durationMs: 400),
      ],
    ),
    MusicGlossaryEntry('Silencio', 'Ritmo', 'Intervalo de tiempo sin sonido.', [
      _unison,
      (midi: 60, startMs: 1100, durationMs: 500),
    ]),
  ];

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .trim();

  static List<MusicGlossaryEntry> search(String query) {
    final q = _normalize(query);
    return entries
        .where(
          (entry) => _normalize(
            '${entry.term} ${entry.category} ${entry.definition}',
          ).contains(q),
        )
        .toList(growable: false);
  }
}
