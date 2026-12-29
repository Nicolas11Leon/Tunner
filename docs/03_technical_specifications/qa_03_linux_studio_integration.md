# Cobertura de integración de DJ, afinador y partituras en Linux

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-03`
- **Título Oficial:** Cobertura de los flujos de estudio bajo Xvfb
- **Estado:** Review
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-27
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen Ejecutivo

Los escenarios de escritorio ejercitan controles de los tres módulos y verifican las conexiones con sus servicios. El trabajo Linux/Xvfb los descubre con el patrón `integration_test/*_integration_test.dart`.

## 2. Contexto del Problema y Justificación Teórica

El trabajo existente comprueba el arranque y la conversión de partituras, pero esos escenarios no ejercitan el transporte de los decks, la indicación del afinador ni la edición desde la interfaz. La señal de referencia es una senoide PCM16 monofónica de 440 Hz. Una partitura MusicXML conocida aporta un oráculo reproducible para importación y deshacer.

## 3. Especificación Funcional Detallada

- **REQ-01:** Reproducir ambos decks, mover el crossfader a los extremos y pausar. Comprobar el transporte y las ganancias en el reproductor en memoria.
- **REQ-02:** Activar captura desde el afinador, alimentar PCM y comprobar `La4` y `440.0 Hz` en pantalla. Desactivar captura y comprobar que desaparezca la lectura. Hay un escenario por modo: el inicial, Simple, sin tocar ningún ajuste, y Pro, elegido con el botón de la barra superior. En los dos se comprueba que el botón arranca y para el puerto de captura.
- **REQ-03:** Seleccionar una partitura MusicXML, comprobar el resultado, cambiar una nota desde el editor y deshacer. Verificar que se recuperen la nota y la duración originales.

Si no aparece el resultado de un flujo asíncrono dentro de su plazo de prueba, el escenario falla con el nombre del estado que esperaba. Se comprueba el cese de la captura y del transporte por sus controles.

## 4. Diseño Técnico y Arquitectura de la Solución

La aplicación conserva sus entidades y puertos. Los escenarios montan los widgets de producción con sus modelos de vista reales. Se suministra PCM desde un puerto de captura manual, se usa reproducción y síntesis en memoria y el selector entrega bytes MusicXML preparados en la prueba.

## 5. Criterios de Rendimiento y Benchmarking

Las esperas limitan cuánto tarda un fallo de integración en aparecer. No miden latencia real de micrófono, CPU, FPS ni rendimiento del dispositivo de audio. Tampoco comprueban el micrófono físico: la entrada es una senoide calculada.

## 6. Plan de Pruebas y Validación

- Ejecutar `flutter analyze --no-pub`.
- Ejecutar `xvfb-run -a flutter test integration_test/studio_workflows_integration_test.dart -d linux --no-pub`.
- Consultar el trabajo `Run Integration Tests (Linux Xvfb)` en CI antes de integrar el PR.

## 7. Referencias Técnicas

- [Plan QA-03](../01_implementation_plans/plan_qa_03_linux_studio_integration.md).
- [Trabajo Linux Xvfb](../../.github/workflows/ci.yml).
