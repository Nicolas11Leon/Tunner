# DOC-TUNER-2026-02: Filtro de tesitura

- Estado: Review
- Fecha: 2026-12-11
- Fase: Global
- Autor: Codex

## 1. Resumen ejecutivo
El filtro de instrumento atenúa señales fuera de la tesitura antes de estimar el tono; el modo universal conserva la señal acondicionada previa.

## 2. Contexto y fundamento
Un rechazo posterior del candidato no impide que una interferencia dominante determine el candidato. Dos filtros biquad en cascada, paso alto y bajo Butterworth, implementan la banda. Cada sección usa Q=1/√2, ω=2πfc/fs y α=sin(ω)/(2Q); sus coeficientes siguen el Audio EQ Cookbook. Los cortes corresponden a los márgenes del instrumento y deben estar entre cero y Nyquist.

## 3. Especificación funcional
REQ-01: aplicar la banda solamente si está habilitada y sus límites son finitos, positivos y ordenados. REQ-02: al cambiar configuración o frecuencia de muestreo se reinicia el estado. Para límites inválidos o superiores a Nyquist se omite el filtro. No se promete rechazo absoluto ni eliminación de componentes dentro de banda.

## 4. Diseño técnico
Dominio: procesamiento PCM acondicionado en el pipeline, secciones con estado constante. Infraestructura: sin cambios. Presentación: sin cambios.

## 5. Rendimiento
Dos secciones realizan trabajo lineal por muestra, sin reservas por bloque ni esperas activas. La latencia y CPU reales dependen del dispositivo; no se han medido.

## 6. QA
Validar respuesta fuera y dentro de banda, continuidad entre bloques, bypass y configuración, además de pruebas existentes del pipeline.

## 7. Referencias
[W3C Audio EQ Cookbook](https://www.w3.org/TR/audio-eq-cookbook/); [spike](../spikes/tuner_02_pasabanda.md).
