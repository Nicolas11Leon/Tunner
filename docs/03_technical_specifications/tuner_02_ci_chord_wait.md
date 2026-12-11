# DOC-TUNER-02-CI · Espera del resultado estable del acorde

Global · Review · 2026-12-11 · Codex

## 1. Resumen ejecutivo

El test del chord corpus terminaba su espera con cualquier acorde reconocido. Una ventana parcial puede producir una triada provisional antes de que el worker procese la entrada completa; por eso una corrida obtuvo C menor y falló, aunque la señal completa corresponde a C mayor.

## 2. Contexto y fundamento

El procesamiento de bloques es asíncrono entre captura y worker DSP. Un estado reconocido no implica que sea el resultado final de la señal completa. El test espera un símbolo C con calidad mayor. Las señales de timbre y acorde cruzan el isolate DSP; su límite de espera aumenta de 5 a 15 segundos para tolerar carga del runner, sin alterar el flujo de producción.

## 3. Especificación funcional

- **REQ-01:** La prueba de reproducción espera el acorde C mayor antes de afirmar raíz, calidad, sample rate y número de voces.
- **REQ-02:** Las esperas de resultados entre isolates pueden durar hasta 15 segundos antes de fallar.
- **REQ-03:** No cambia la política de reconocimiento ni se descartan resultados intermedios en producción.

## 4. Diseño técnico

El test usa el predicado compuesto `symbol == 'C' && quality == ChordQuality.major` en `_waitFor` y configura 15 segundos para la recepción de timbre y acorde. Sin cambios en dominio, datos o presentación.

## 5. Rendimiento

Sin impacto de producto. La espera cede el isolate de test usando el helper existente.

## 6. Validación

Ejecutar `test/golden_acoustic/chord_truth_corpus_test.dart`, `test/features/chord_analyzer/a2_us_1_5_chord_dsp_isolate_regression_test.dart` y el CI del PR #854.

## 7. Referencias

- `test/golden_acoustic/chord_truth_corpus_test.dart`
- `lib/features/chord_analyzer/domain/polyphonic_chord_recognizer.dart`
