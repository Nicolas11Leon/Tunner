/// Constantes canonicas de resolucion temporal para el nucleo de teoria musical de Tunner.
///
/// Pure Dart: cero dependencias de Flutter, UI, I/O o plugins de plataforma.
library;

/// Resolucion temporal canonica en pulsos por negra (Pulses Per Quarter Note).
///
/// Derivacion matematica (AGENTS §5.3):
/// $$\text{PPQ} = 960 = 2^6 \times 3 \times 5 = 64 \times 15$$
/// Esta factorizacion prima garantiza division entera exacta para todas las
/// subdivisiones musicales estandar de la negra:
/// - 2 (corchea): 480 ticks
/// - 3 (tresillo de corchea): 320 ticks
/// - 4 (semicorchea): 240 ticks
/// - 5 (quintillo): 192 ticks
/// - 6 (seisillo): 160 ticks
/// - 8 (fusa): 120 ticks
/// - 10 (decillo): 96 ticks
/// - 12 (tresillo de fusa): 80 ticks
/// - 15 (grupo 15:8): 64 ticks
/// - 16 (semifusa): 60 ticks
/// - 32 (garrapatea): 30 ticks
const int ppq = 960;

/// Pulsos por negra de la rejilla legacy de semicorcheas (`1/16`, 4 ticks = 1 negra).
const int legacyTicksPerQuarter = 4;

/// Factor exacto de conversion desde ticks legacy `1/16` hacia `PPQ = 960`:
/// $$\text{ticks}_{960} = \text{ticks}_{16} \times \frac{960}{4} = \text{ticks}_{16} \times 240$$
const int legacyTickToPpq960Factor = ppq ~/ legacyTicksPerQuarter;

/// Conjunto canonico de divisores enteros exactos garantizados por [ppq].
const List<int> canonicalPpqDivisors = <int>[
  2,
  3,
  4,
  5,
  6,
  8,
  10,
  12,
  15,
  16,
  32,
];
