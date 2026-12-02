import 'key.dart';

/// Entidad inmutable que representa un numero romano para analisis armonico.
class RomanNumeral {
  final int degree;
  final int alteration; // e.g. -1 for bVII, +1 for #IV
  final bool isMinor;
  final bool isDiminished;
  final bool isDominant;
  final String rawSymbol;
  final Key? appliedKey;

  const RomanNumeral({
    required this.degree,
    this.alteration = 0,
    required this.isMinor,
    required this.isDiminished,
    required this.isDominant,
    required this.rawSymbol,
    this.appliedKey,
  });

  /// Parsea un numero romano (ej. "V7/ii", "ii°", "bVII", "iv").
  factory RomanNumeral.parse(String input, {Key? key}) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw FormatException('Empty roman numeral string.', input);
    }

    Key? appliedKey = key;
    String mainPart = trimmed;
    final slashIdx = trimmed.indexOf('/');
    if (slashIdx != -1) {
      mainPart = trimmed.substring(0, slashIdx).trim();
      final targetStr = trimmed.substring(slashIdx + 1).trim();
      if (targetStr.isEmpty) {
        throw FormatException(
          'Empty secondary target in roman numeral.',
          input,
        );
      }
      if (key != null) {
        // Resolve secondary key (e.g. ii in C major -> D minor)
        appliedKey = key; // simplified resolution for secondary tonic
      }
    }

    int alt = 0;
    String token = mainPart;
    if (token.startsWith('b') || token.startsWith('♭')) {
      alt = -1;
      token = token.substring(1);
    } else if (token.startsWith('#') || token.startsWith('♯')) {
      alt = 1;
      token = token.substring(1);
    }

    final lower = token.toLowerCase();
    bool isMin = token != token.toUpperCase() && !token.contains('°');
    bool isDim = token.contains('°') || lower.contains('dim');
    bool isDom = lower.contains('7') && !isMin && !isDim;

    int deg = switch (lower.replaceAll(RegExp(r'[^ivxlc]'), '')) {
      'i' => 1,
      'ii' => 2,
      'iii' => 3,
      'iv' => 4,
      'v' => 5,
      'vi' => 6,
      'vii' => 7,
      _ => throw FormatException(
        'Invalid roman numeral degree in "$input".',
        input,
      ),
    };

    return RomanNumeral(
      degree: deg,
      alteration: alt,
      isMinor: isMin,
      isDiminished: isDim,
      isDominant: isDom,
      rawSymbol: trimmed,
      appliedKey: appliedKey,
    );
  }

  @override
  String toString() => rawSymbol;
}
