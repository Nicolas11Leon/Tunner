/// Clave musical asignada por defecto a un instrumento o particella.
enum InstrumentClef {
  treble('Clave de Sol', '𝄞'),
  bass('Clave de Fa', '𝄢'),
  alto('Clave de Do en 3a (Alto)', '𝄡'),
  tenor('Clave de Do en 4a (Tenor)', '𝄡'),
  treble8va('Clave de Sol octavada (Treble 8va)', '𝄞8'),
  grandStaff('Gran Pentagrama (Sol + Fa)', '𝄞/𝄢'),
  percussion('Clave de Percusion', '𝄥');

  final String displayName;
  final String symbol;

  const InstrumentClef(this.displayName, this.symbol);
}
