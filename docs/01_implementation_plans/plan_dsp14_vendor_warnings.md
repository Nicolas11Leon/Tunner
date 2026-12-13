# Plan DSP-14: compilación C limpia con miniaudio

- **ID del Plan:** PLAN-FASE1-DSP14-2026-659
- **Fase del Proyecto:** Fase 1
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0308](../04_adrs/0308_dsp14_vendor_warning_boundary.md)
- **Documento Funcional Base:** [DOC-DSP-14](../03_technical_specifications/dsp14_vendor_warning_boundary.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario
Eliminar los tres warnings GCC reproducidos al compilar el motor nativo bajo `-Wall -Wextra`, sin ocultar warnings emitidos por código propio de Tunner ni cambiar el proveedor vendorizado.

### 1.2 Límites
- **Incluido:** delimitar la inclusión de `miniaudio.h` con pragmas diagnósticos GCC/Clang acotados a los dos diagnósticos emitidos actualmente; comprobar compilación GCC, Clang y MSVC; aislar el job Xvfb de una fuente APT externa no necesaria.
- **Excluido:** editar el archivo upstream, desactivar `-Wall/-Wextra`, elevar todos los warnings a errores o modificar DSP/audio.

## 2. Dependencias y tecnología
- C11 y compiladores GCC/Clang del sistema.
- Sin dependencias nuevas, cambios de ABI, FFI o runtime.
- Los pragmas solo afectan el cuerpo de la cabecera de terceros incluida y se restauran inmediatamente.

## 3. Pasos
1. Reproducir la compilación base con CMake y registrar origen y tipo de warnings.
2. Envolver la inclusión de miniaudio con push/ignored/pop para `-Wunused-but-set-variable` y `-Wunused-result`, bajo guardas compatibles con GCC/Clang.
3. Recompilar localmente con GCC y Clang; automatizar builds `/WX` y `-Werror` en Linux, macOS y Windows, habilitando `/experimental:c11atomics` para MSVC; ejecutar las verificaciones nativas de regresión y CI.

## 4. Rollback
- **Punto de restauración:** `ee741382093e07cfdd7a2906eb47e38a20f501fb` (`qa`).
- **Mitigación:** revertir el commit; no se cambia comportamiento de audio.

## 5. Criterios de aceptación
- [x] Código propio y motor compilan sin warnings GCC/Clang bajo `-Wall -Wextra`.
- [x] Las opciones de advertencia permanecen habilitadas y otros diagnósticos de Tunner siguen visibles.
- [x] GCC 13.3 y Clang 18 compilan localmente sin warnings; diagnóstico propio posterior a la cabecera permanece habilitado.
- [ ] Builds estrictos automatizados en Linux GCC/Clang, macOS Clang y Windows MSVC pasan.
- [x] `bash native/engine/tests/check_realtime.sh` pasa; build Android de CI compila el artefacto nativo.
- [x] DOC, UC, ADR e índice enlazados; archivo fuente bajo 700 LOC.

## 6. Estado
Compilación GCC 13.3 inicial reproduce tres warnings, todos originados en `third_party/miniaudio.h`: un `-Wunused-but-set-variable` y dos `-Wunused-result` en lecturas ALSA. CI #1120 identificó dos fallos de entorno/configuración: MSVC no tenía habilitados sus atomics C11 experimentales; el job Xvfb abortó cuando el repositorio APT de Microsoft devolvió HTTP 403, aunque no necesita paquetes de ese repositorio. Se habilita la opción requerida y el job Xvfb desactiva temporalmente esa fuente externa antes de instalar paquetes. Repetir CI y validar todos los jobs antes de completar la aceptación.
