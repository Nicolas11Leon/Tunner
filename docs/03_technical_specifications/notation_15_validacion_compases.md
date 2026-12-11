# Validación rítmica del compás

- **ID:** DOC-NOTATION-2026-715; **Estado:** Draft; **Fecha:** 2026-12-11; **Fase:** 3; **Autor:** Codex.

## 1. Resumen ejecutivo
El editor identifica compases con huecos o eventos fuera de sus límites y permite rellenar huecos con silencios sin alterar notas.

## 2. Contexto y fundamento
Un compás de numerador n y denominador d ocupa `n × 4 × PPQ / d` ticks. Se evalúa la unión de intervalos de cada voz y pentagrama: las notas simultáneas de un acorde no suman tiempo adicional. [MusicXML 4.0](https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/chord/) define que una nota de acorde no avanza la posición musical.

## 3. Especificación funcional
- REQ-01: informar huecos y eventos fuera de límites en el compás seleccionado.
- REQ-02: rellenar todos los huecos de cada voz presente sin eliminar eventos, solo mediante acción explícita.
- REQ-03: rechazar reparación cuando existan eventos fuera de límites o duración no positiva o solapamientos entre ataques diferentes; permitir deshacer.
- Bordes: un compás vacío usa voz 1 y pentagrama 1; anacrusas no se distinguen en el modelo y se muestran como incompletas.

## 4. Diseño técnico
Dominio Dart puro ordena intervalos por voz/pentagrama y calcula huecos; la infraestructura no cambia. Presentación muestra estado y ofrece acción en el editor. El historial existente gestiona el deshacer.

## 5. Rendimiento
Complejidad O(n log n) por ordenación; memoria O(n). Sin operaciones en el hilo de audio ni espera activa.

## 6. Validación
Probar compás vacío, completo, huecos interiores, acordes, voces independientes y límites inválidos; comprobar actualización y deshacer en UI. Ejecutar `flutter analyze --no-pub` y pruebas relevantes.

## 7. Referencias
[MusicXML 4.0: duration](https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/duration/) y [chord](https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/chord/).
