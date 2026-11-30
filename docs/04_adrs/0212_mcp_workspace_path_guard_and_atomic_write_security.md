# ADR 0212: Confinamiento Canonico WorkspacePathGuard, Carga Nativa desde Bundle y Escritura Atomica (Auditoria v2 - Fase P0)

- **Estado:** Aprobado
- **Fecha:** 2026-11-29
- **Autor:** Nicolas Leon
- **Documento Base:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md) y [PLAN-GLOBAL-AUDIT2-2026-001](../05_implementation_plans/plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Contexto

En `DOC-AUDIT-2026-002` se identificaron riesgos de seguridad e integridad de datos de severidad `S0`/`S1`:
1. `MCP-01` y `MCP-02`: el servidor MCP aceptaba ejecucion sin `--workspace` (cayendo a `/` o CWD) y mantenia 13 resolvers de rutas distintos, varios puramente lexicos vulnerables a escape mediante enlaces simbolicos (`Link`).
2. `SEC-03` y `HYG-01`: `NativeDspFfiBridge` intentaba abrir `libtunner_dsp.so` desde el directorio de trabajo actual (CWD) o por nombre sin ruta absoluta, exponiendose a plantado de bibliotecas dinamicas y dejando un binario `.so` versionado en la raiz del repositorio.
3. `SEC-04`, `SEC-08`, `SEC-10`: escrituras directas sobre el archivo destino sin `tmp + flush + rename + .bak`, perdida total de preferencias ante un solo campo corrupto y borrado destructivo sin papelera `.trash`.
4. `SEC-02`, `SEC-05`, `SEC-07`, `SEC-11`: inflado zlib sin presupuesto acumulado en `pdf_score_parser`, descompresion ZIP sin cuota total de bytes y lecturas de disco sin verificacion previa de tamano (`stat()`).

---

## 2. Decision

1. **Guardia Unico `WorkspacePathGuard` en MCP (`A2-US-0.7`):**
   - Exigir `--workspace` valido (o subdirectorio dedicado de soporte de aplicacion), rechazando explicitamente `/` y `$HOME`.
   - Centralizar toda resolucion de rutas de los modulos MCP en `WorkspacePathGuard`, canonicalizando ancestros existentes con `resolveSymbolicLinksSync()` y rechazando symlinks que apunten fuera de la raiz confinada o en el componente hoja.
2. **Carga Exclusiva desde el Bundle de la Aplicacion (`A2-US-0.8`):**
   - Resolver `libtunner_dsp` unicamente relativo al directorio del ejecutable (`File(Platform.resolvedExecutable).parent`) y ubicaciones oficiales del bundle de cada sistema operativo, admitiendo `customLibraryPath` explicito hacia `build/native/` exclusivamente en tests y eliminando `libtunner_dsp.so` de la raiz del repositorio.
3. **Escritura Atomica Universal, Cuarentena y Papelera (`A2-US-0.9`):**
   - Implementar utilidad `atomicWriteBytes` / `atomicWriteString` (`<target>.tmp.<pid>.<nonce>` -> `flush: true` -> respaldo `.bak` -> `rename` atomico), cuarentena `.corrupt-<timestamp>` con parseo campo a campo tolerante y `schemaVersion` en settings, no sobrescritura accidental en `movePath` y envio a `.trash` al eliminar.
4. **Topes Deterministas de Inflado y Lectura (`A2-US-0.10`):**
   - Imponer presupuestos estrictos por stream y por documento en `pdf_score_parser` y en el codec ZIP de paquetes `.tunner`, asi como verificacion previa `stat()` por categoria de archivo y confinamiento activo en `LocalProjectStorageRepository`.

---

## 3. Consecuencias

### 3.1 Positivas
- Elimina por diseno vectores de *path traversal*, escape por symlink, *DLL/SO planting*, bombas de descompresion y corrupcion de proyectos ante cierres abruptos.

### 3.2 Compromisos y Mitigaciones
- Los tests que invoquen herramientas MCP con rutas relativas o FFI nativo deben pasar un directorio temporal confinado (`Directory.systemTemp.createTempSync`) y `customLibraryPath` apuntando a `build/native/`.

---

## 4. Verificacion

- Pruebas automatizadas con enlaces simbolicos (`Link`), simulacion de corte a mitad de escritura, bombas zlib/ZIP sinteticas y rechazo de carga FFI desde CWD.
