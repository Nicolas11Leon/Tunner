# Plan ARCH-09: contrato uniforme de rutas del workspace

- **ID del Plan:** PLAN-FASE1-ARCH-2026-634
- **Fase del Proyecto:** Fase 1
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0297](../04_adrs/0297_arch09_workspace_paths.md)
- **Documento Funcional Base:** [DOC-ARCH-09](../03_technical_specifications/arch09_workspace_paths.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario
Hacer que los repositorios local y en memoria compartan un contrato explícito para rutas del workspace y preserven firmas asíncronas uniformes.

### 1.2 Límites
- **Incluido:** value object puro para normalizar rutas lógicas del workspace; uso en implementaciones local y memoria; validación de traversal, NUL y prefijos de unidad; pruebas de paridad.
- **Excluido:** cambiar el directorio físico raíz configurado, reescribir las rutas expuestas por entidades, o alterar el flujo de papelera.

## 2. Dependencias y tecnología
- Dart puro; sin paquetes nuevos ni dependencias Flutter en el dominio.
- Todas las operaciones de `StudioFileSystemRepository` continúan devolviendo `Future`.

## 3. Pasos
1. Añadir un tipo de dominio que normalice la ruta lógica virtual de forma portable.
2. Aplicar el mismo canonicalizador a todas las operaciones del repositorio en memoria y a la resolución local segura.
3. Migrar consumidores que pasaban rutas físicas a rutas lógicas y probar el parser/paridad local-en memoria, incluidos root, traversal, drive, UNC y NUL.
4. Ejecutar pruebas de filesystem y seguridad, ARCH-07/Tarjan y análisis estático.

## 4. Rollback
- **Punto de restauración:** `ee741382093e07cfdd7a2906eb47e38a20f501fb` (`qa`).
- **Mitigación:** revertir el commit; el root físico continúa inyectado separadamente.

## 5. Criterios de aceptación
- [x] Todas las operaciones siguen asíncronas y documentan la ruta lógica relativa a la raíz.
- [x] Local y memoria normalizan equivalentes de igual modo, incluido abrir en el explorador.
- [x] Traversal, NUL, UNC y prefijos de unidad se rechazan antes del acceso al almacenamiento.
- [x] Pruebas de filesystem, seguridad e import graph/Tarjan pasan; `flutter analyze --no-pub` sin issues.
- [ ] PR independiente hacia `qa` cierra #634.

## 6. Estado
Verificación local completada: pruebas de filesystem (11), sandbox de archivos (4), import graph/Tarjan (13) y `flutter analyze --no-pub` limpios. CI remota detectó que la prueba de grabación DJ entregaba una ruta física a `saveRecordingToDisk`, que ahora recibe una ruta lógica del workspace; la prueba se migró a `/test_mix.wav` y conserva la aserción sobre el archivo físico resuelto bajo el root configurado. CI #1072 (`49115715677`) y secret scan #88 (`49115715549`) pasan en `d127684696066d109475749cc15144c567daab3a`.
