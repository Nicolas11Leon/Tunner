# TUNER-10: análisis polifónico en el worker

- ID: DOC-TUNER-2026-824
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen

El servicio de captura ejecuta el pipeline de tono en un isolate persistente y entrega resultados preparados a la interfaz.

## 2. Contexto y fundamento

Para una nota MIDI m y referencia A4, f(m)=A4·2^((m-69)/12). El índice MIDI de su armónico h se obtiene redondeando 69+12·log2(h·f(m)/A4). El límite audible para el análisis es la frecuencia de Nyquist, fs/2. Estas relaciones son constantes mientras no cambien la referencia ni fs.

## 3. Requisitos

- REQ-01: FFT, croma y reconocimiento se procesan dentro del worker.
- REQ-02: La tabla se reconstruye al cambiar A4 o fs.
- REQ-03: Se conservan el límite de Nyquist y los índices MIDI válidos.

## 4. Diseño

El worker persistente recibe PCM transferible y devuelve resultados. Mantiene una ventana activa y la última pendiente; las ventanas intermedias se descartan para evitar retrasos acumulados. El análisis de archivos usa un isolate independiente y devuelve el resultado al consumidor antes de actualizar la etiqueta. El detector reutiliza una tabla de frecuencias e índices para evaluar y sustraer armónicos. La interfaz consume las entidades resultantes.

## 5. Rendimiento

La preparación cuesta O(128·H), con H=5. Cada evaluación posterior usa índices y multiplicaciones sin calcular logaritmos por candidato. La memoria de la tabla es fija por detector. La [microprueba](../spikes/tuner10_harmonic_table_benchmark.md) registra tiempos y suma de comprobación; no representa latencia de extremo a extremo.

## 6. Validación

- [x] Comparar índices y límites con las fórmulas.
- [x] Verificar detección y comunicación con el isolate mediante señales sintéticas.
- [x] Ejecutar pruebas del servicio y análisis estático.

## 7. Referencias

- [UC 220: FFT en el isolate DSP](../02_use_cases/220_uc_chord_and_chroma_dsp_isolate_fft.md)
- [Especificación de FFT y croma](chord_and_chroma_dsp_isolate_fft_specification.md)
