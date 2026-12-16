# Plan ARCH-09: contrato uniforme de rutas del workspace

- **ID del Plan:** PLAN-FASE1-ARCH-2026-634
- **Fase del Proyecto:** Fase 1
- **Estado:** Completado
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
- [x] La [PR #890](https://github.com/Nicolas11Leon/Tunner/pull/890) se integró en `qa` y cerró [#634](https://github.com/Nicolas11Leon/Tunner/issues/634).

## 6. Estado

Verificación local completada: pruebas de filesystem (11), sandbox de archivos (4), import graph/Tarjan (13) y `flutter analyze --no-pub` limpios. La prueba de grabación DJ enviaba una ruta física a `saveRecordingToDisk`; se migró a `/test_mix.wav` y se conserva la aserción sobre el archivo físico resuelto bajo el root configurado.

La [corrida CI #1114](https://github.com/Nicolas11Leon/Tunner/actions/runs/49175527906) y el [secret scan #131](https://github.com/Nicolas11Leon/Tunner/actions/runs/49175527922) pasaron en el head final `918c966d23a76e15b21760173f319762432ff829`. La integración en `qa` quedó registrada como `f39b57615068d671d2e62e3e638cf86efa9f86ba`.
