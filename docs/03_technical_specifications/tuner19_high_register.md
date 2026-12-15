# DOC-TUNER-2026-19: Registro agudo

- Estado: Review
- Fecha: 2026-12-15
- Fase: 1
- Autor: Equipo Tunner

## 1. Resumen
Verificar el estimador en el registro agudo, incluido C8.

## 2. Fundamento
La frecuencia MIDI se calcula como f = 440 × 2^((midi − 69)/12).
La desviación es 1200 log2(f estimada / f de referencia).

## 3. Requisitos
Cada nota por encima de 2 kHz debe detectarse dentro de 3 cents, sin salto
de octava, para señales puras y armónicas.

## 4. Diseño
La prueba usa MPM y el refinamiento espectral Hann existentes. No se modifica
la ruta de captura ni se añaden dependencias.

## 5. Rendimiento
La matriz se ejecuta fuera del bucle de audio durante las pruebas.

## 6. Validación
Ejecutar la matriz a 44.1, 48 y 96 kHz y el análisis estático.

## 7. Referencia
ADR 0211: corpus acústico y musical.
