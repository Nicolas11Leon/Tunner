# Auditoría QA-02: superficies y desplazamiento en tests

- **ID:** DOC-QA-2026-02; **Estado:** Draft; **Fase:** 4.
- **Fecha:** 2026-12-11; **Autor:** equipo Tunner.

## 1. Resumen ejecutivo
Las pruebas de interacción deben recibir eventos reales en los controles previstos y restaurar el tamaño de la superficie para no contaminar otras pruebas. Se auditan los patrones existentes y se endurecen los flujos seleccionados con verificación de hit-test.

## 2. Contexto y fundamento
El tamaño y densidad de `TestFlutterView` determinan el área lógica visible. Un finder puede encontrar un widget que se ha montado pero cuyo centro queda fuera del área desplazable; una prueba que solo lo busca no confirma que el toque llegue al control. Los ciclos de animación persistentes pueden impedir que `pumpAndSettle` termine, por lo que se conserva solo donde existen transiciones finitas verificadas.

## 3. Requisitos y casos de borde
- REQ-01: un test que cambia tamaño/densidad los restaura mediante `addTearDown`.
- REQ-02: los controles de los flujos auditados deben ser alcanzables por hit-test; un fallo produce error, no aviso ignorado.
- REQ-03: asegurar visibilidad de objetivos que pueden quedar fuera de un área con scroll.
- Casos de borde: vista pequeña, scroll anidado y controles que desaparecen tras una acción. Mantener verificaciones funcionales posteriores al toque.

## 4. Diseño técnico
Cambios únicamente en `test/`; no se cambia dominio, infraestructura, presentación de producción, dependencias ni contratos. Cada prueba usa la API de vista que Flutter proporciona y restaura sus valores al terminar.

## 5. Rendimiento
No hay ruta de audio o render de producción modificada. La duración se observa en los comandos focalizados; no se establecen metas de latencia sin medición.

## 6. Verificación
Auditoría estática inicial: 176 archivos contienen `testWidgets`, 131 contienen `tester.tap`, 100 establecen superficie física o lógica y 42 usan ayudas de visibilidad o scroll. Estas cifras identifican presencia textual y no equivalen al número de casos con fallos. Se validan los flujos modificados, el analizador y la CI completa.

## 7. Referencias
- [WidgetController.ensureVisible](https://api.flutter.dev/flutter/flutter_test/WidgetController/ensureVisible.html).
- [WidgetController.hitTestWarningShouldBeFatal](https://api.flutter.dev/flutter/flutter_test/WidgetController/hitTestWarningShouldBeFatal.html).
- [TestFlutterView](https://api.flutter.dev/flutter/flutter_test/TestFlutterView-class.html).

### Resultado de los flujos revisados
En 800 × 600 píxeles lógicos, el selector de temperamentos encontró Kirnberger I con `scrollUntilVisible`, pero su centro no recibía el toque: un test con advertencias de hit-test tratadas como error falló de forma reproducible. Centrar el objetivo dentro del scroll permitió seleccionar el temperamento y confirmar el estado del ViewModel. Los flujos del descomponedor y generador de ejercicios pasaron con controles visibles y hit-test estricto. Las nueve pruebas de los tres archivos pasaron; `flutter analyze --no-pub` no reportó incidencias.

El inventario textual cubre la suite, pero la revisión funcional detallada y los cambios de esta entrega comprenden esos tres archivos. El inventario no demuestra que los demás casos estén libres de sensibilidad a viewport o scroll.
