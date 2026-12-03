/// Tabla pura de desviaciones microtonales por grado cromatico respecto al
/// Temperamento Igual 12-EDO, expresada en cents.
///
/// Desacopla el nucleo de teoria musical pura (`lib/core/domain/theory/`) de los
/// modelos de presentacion o dominio especificos de cada modulo.
class PitchTemperament {
  /// Identificador canonico del sistema de afinacion (ej. 'equal', 'just_intonation').
  final String id;

  /// Nombre descriptivo del temperamento.
  final String name;

  /// Lista de 12 desviaciones en cents ordenadas cromaticamente desde `rootKey` (0..11).
  final List<double> centsOffsets;

  const PitchTemperament({
    required this.id,
    required this.name,
    required this.centsOffsets,
  });

  /// Temperamento Igual estandar (12-EDO): 12 semitonos identicos de 100 cents.
  static const PitchTemperament equal = PitchTemperament(
    id: 'equal',
    name: 'Temperamento Igual (12-EDO)',
    centsOffsets: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
  );
}
