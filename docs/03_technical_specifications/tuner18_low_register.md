# TUNER-18: evidencia temporal del registro grave

- ID: DOC-TUNER-2026-826
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
El pipeline confirma graves después de reunir una cantidad suficiente de
periodos, manteniendo la primera estimación rápida para notas agudas.

## 2. Fundamento
Para frecuencia f y muestreo fs, el retardo es fs/f. Se exigen
N = ceil(2.25 fs/f) muestras para conservar al menos 1.25 periodos de
solapamiento en la NSDF. B0 = 30.87 Hz requiere 3500 muestras a 48 kHz;
la siguiente potencia de dos es 4096. A 96 kHz requiere 6998 y se usan 8192.

## 3. Requisitos
- REQ-01: retrasar la confirmación grave hasta reunir la evidencia requerida.
- REQ-02: mantener geometría y comportamiento de notas agudas.
- REQ-03: usar la frecuencia de muestreo efectiva.

## 4. Diseño
El dominio calcula el mínimo por candidato. El pipeline reinicia el bloqueo
tonal mientras la ventana sea insuficiente. La interfaz consume la salida usual.

## 5. Rendimiento
El cálculo por candidato es constante. La espera acústica depende de f;
la ventana y los saltos existentes limitan el coste de CPU.

## 6. Validación
Pruebas sintéticas B0, frecuencias efectivas y regresiones del pipeline.
Se comprobarán arranque, precisión y cambio de muestreo.

## 7. Referencias
[TunerDspConstants](../../lib/features/tuner/domain/tuner_dsp_constants.dart).
