# Metadatos del Documento

- **ID:** DOC-TUNER-2026-16
- **Título:** Relación visual de parciales con la fundamental
- **Estado:** Approved
- **Fecha:** 2026-12-15
- **Fase:** Global
- **Autor:** Tunner

## 1. Resumen Ejecutivo
El laboratorio muestra cada parcial respecto de la fundamental para facilitar la comparación del timbre.

## 2. Contexto y fundamento
Las barras existentes se normalizan al máximo espectral. La relación respecto de H1 es A_k/A_1; en decibelios es 20 log10(A_k/A_1). El cociente de amplitudes normalizadas conserva esta relación cuando H1 es positivo.

## 3. Especificación funcional
Se identifica H1 como referencia y se muestra el porcentaje de amplitud de cada parcial respecto de H1. Sin señal o sin fundamental medible se indica ausencia de dato. Los porcentajes pueden superar 100%.

## 4. Diseño técnico
El analizador conserva la normalización de las barras. La presentación calcula el cociente a partir de los resultados del dominio existentes, sin realizar FFT en la interfaz. El laboratorio consume la telemetría acústica.

## 5. Rendimiento
O(8) operaciones por actualización, sin asignaciones de buffers de audio ni trabajo de hardware en la interfaz. La latencia depende de la telemetría existente.

## 6. Validación
Pruebas de señal con segundo parcial dominante, referencia ausente y visualización de H1 a H8. Verificación de regresión en CI.

## 7. Referencias
[Caso de uso 20](../02_use_cases/20_uc_fft_harmonic_spectrogram.md); definición de amplitud en decibelios.
