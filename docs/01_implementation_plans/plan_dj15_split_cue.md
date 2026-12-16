# Plan de implementación de Split-Cue

- ID: PLAN-F3-DJ15-2026-822
- Fase: 3
- Estado: En progreso
- ADR: [0335](../04_adrs/0335_dj_split_cue.md)
- Documento funcional: [DJ-15](../03_technical_specifications/dj15_split_cue.md)

## 1. Alcance y objetivos

Enviar la preescucha seleccionada a L y el master mono a R de una salida estéreo. Incluye grafo nativo, contrato de control y conexión con la consola. La captura del master conserva su mezcla estéreo.

## 2. Dependencias y riesgos

Se utilizan Flutter, Dart y el motor C11 existentes. No se incorporan dependencias. La salida física debe ser estéreo; al activarse, ambos canales físicos quedan destinados a la escucha dividida.

## 3. Ejecución

1. Definir el contrato de selección de pistas y matriz de canales.
2. Sumar la señal de preescucha antes del fader y aplicar la matriz a la salida.
3. Conectar los controles de la consola al motor y reflejar la disponibilidad.
4. Validar separación, selección, silencio y captura con señales sintéticas y pruebas de arquitectura.

## 4. Reversión

Revertir el commit de esta implementación sobre la base e4140d7b. Desactivar Split-Cue restaura la salida estéreo normal.

## 5. Aceptación

- [ ] Matriz L/R y preescucha independiente del fader verificadas.
- [ ] Captura del master sin alteración por la matriz.
- [ ] Análisis estático, pruebas y CI aprobados.
