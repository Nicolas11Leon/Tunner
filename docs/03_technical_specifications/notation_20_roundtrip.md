# Ida y vuelta de MusicXML

- **ID:** DOC-NOTATION-2026-713; **Estado:** Draft; **Fecha:** 2026-12-11; **Fase:** 3; **Autor:** Codex.

## 1. Resumen ejecutivo
La importación y exportación MusicXML debe preservar la semántica musical comprobable en el corpus de 30 piezas. No debe ocultarse un fallo mediante una aserción debilitada.

## 2. Contexto y fundamento
MusicXML representa duraciones mediante divisiones por negra, distingue voces y alteraciones, y permite partes con timbres y transposición. El modelo intermedio debe preservar los datos que el exportador necesita para reconstruirlos.

## 3. Especificación funcional
- REQ-01: ejecutar los casos MusicXML sin omisiones y comparar semántica antes y después de exportar.
- REQ-02: conservar alteraciones, ritmos, voces, transposición, dinámica y tempo cuando se representen en el modelo.
- Error: entradas inválidas deben ser rechazadas y no sustituidas por datos inventados.

## 4. Diseño técnico
El dominio conserva entidades musicales sin depender de Flutter. Datos analiza XML; el exportador de dominio serializa el modelo. Presentación no cambia.

## 5. Rendimiento
No introducir espera activa ni trabajo síncrono de audio; mantener complejidad proporcional al tamaño de la partitura.

## 6. QA
Ejecutar corpus completo con MusicXML, análisis estático y pruebas de regresión asociadas. Registrar honestamente fallos no resueltos.

## 7. Referencias
[MusicXML 4.0](https://www.w3.org/2021/06/musicxml40/), [duration](https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/duration/), [chord](https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/chord/).

## 8. Resultado parcial del diagnóstico

El corpus completo con skips desactivados mostró fallos en MusicXML P18, P19 y P24–P29; MIDI P12, P13, P18–P20, P28 y P29; y ABC P11–P13, P21, P23–P29. La aserción rítmica debe convertir cuartos a ticks usando la resolución del compás, no una constante legacy de cuatro ticks. Tras corregirla, MusicXML P20 pasa sin cambiar la tolerancia ni la expectativa musical. Se habilitan seis casos MusicXML de alteraciones y quince MIDI previamente omitidos que ya pasan. El corpus queda con 94 pruebas aprobadas y 26 omitidas; el issue permanece abierto. Los tresillos requieren selección de resolución coherente entre todas las partes del mismo compás. Transposición, tempo, dinámica, percusión y los casos MIDI/ABC restantes siguen pendientes.
