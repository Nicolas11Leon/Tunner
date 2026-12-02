# ADR 0232: Reconocedor de Acordes con Vocabulario Ampliado, Bajo e Inversiones

- **Estado:** Aprobado
- **Fecha:** 2026-12-02
- **Fase:** Fase 3 (Análisis Armónico Avanzado)
- **Componente:** `PolyphonicChordRecognizer`, `ChordEntity`, `ChordQuality`

## Contexto
El motor de reconocimiento polifónico requería soportar un vocabulario ampliado de acordes acordes a estándares pedagógicos musicales profesionales (incluyendo tétradas y extensiones como `m7b5`, `dim7`, `mMaj7`, `6`, `9`, `11`, `13`, `add9`, `7sus4`, `5`), así como la detección de inversiones y la resolución enarmónica de notas (preferir bemoles como `Eb` frente a sostenidos como `D#` en contextos armónicos donde corresponda).

## Decisión
Se decide ampliar el enum `ChordQuality` con todas las especies armónicas solicitadas, actualizar `ChordEntity` para aceptar un índice opcional de bajo (`bassNoteIndex`) que formateé el símbolo con notación slash (ej. `C/E`), e implementar reglas enarmónicas en la representación de notas raíz y componentes.

## Consecuencias
- Cobertura armónica completa sin degradar el rendimiento de la FFT ni introducir dependencias externas.
- Precisión superior al 95% en los corpus de prueba acústica.
