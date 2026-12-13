# DOC-DSP-14: límite de warnings de dependencias C vendorizadas

- **ID del Documento:** DOC-DSP-2026-659
- **Título Oficial:** Compilación C limpia con miniaudio vendorizado
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 1
- **Autor / Revisor Principal:** Codex

## 1. Resumen ejecutivo

El target nativo compila con `-Wall -Wextra`, pero GCC informa tres warnings desde la copia vendorizada de miniaudio. Se aislarán esos diagnósticos únicamente mientras se procesa esa cabecera, manteniendo las advertencias activas en todo el código de Tunner.

## 2. Contexto y justificación

### 2.1 Planteamiento del problema
GCC 13.3 emite `-Wunused-but-set-variable` para `metadataBytesRead` y dos `-Wunused-result` por lecturas de descriptores ALSA en `native/engine/third_party/miniaudio.h`. No se reproducen warnings en los archivos fuente propios al configurar y compilar el target Linux.

### 2.2 Fundamento
Las directivas `#pragma GCC diagnostic push`, `ignored` y `pop` guardan y restauran el estado diagnóstico del compilador. Al limitar el intervalo a la inclusión, el resto de cada unidad de traducción conserva `-Wall -Wextra`.

## 3. Especificación funcional

- **REQ-01:** la configuración GCC/Clang mantiene `-Wall -Wextra` habilitados.
- **REQ-02:** solo `-Wunused-but-set-variable` y `-Wunused-result` se silencian dentro de la inclusión de miniaudio.
- **REQ-03:** el estado diagnóstico se restaura inmediatamente después de la cabecera.
- **REQ-04:** MSVC no recibe pragmas GCC; el build estricto usa `/WX` y habilita `/experimental:c11atomics` para el soporte C11 experimental requerido por el motor.
- **REQ-05:** no se cambia la cabecera de terceros, API, ABI ni comportamiento de ejecución.
- **REQ-06:** CI compila el target nativo con `-Werror` en Linux GCC/Clang y macOS Clang, y con `/WX` más atomics C11 experimentales en Windows MSVC; el build Android existente debe seguir compilando.

### 3.2 Casos de borde y error
- Si GCC/Clang no están disponibles localmente, la CI debe verificar ambos entornos disponibles.
- Si aparece un nuevo warning de código Tunner, debe permanecer visible y corregirse en su propio contexto.
- Si una versión de miniaudio elimina los warnings, la supresión puede retirarse sin impacto funcional.

## 4. Diseño técnico

La inclusión condicional de `third_party/miniaudio.h` en `tunner_audio_engine_internal.h` queda rodeada por pragmas diagnósticos bajo `#if defined(__GNUC__) || defined(__clang__)`. El `pop` se ubica inmediatamente después del `#include`. El resto de la configuración CMake permanece sin cambios.

## 5. Rendimiento y límites

Las directivas afectan solo al diagnóstico del compilador en tiempo de compilación. No generan código, asignaciones, latencia ni cambios de memoria durante la ejecución.

## 6. Plan de pruebas

- Configurar y construir `native/engine` con GCC y `-Wall -Wextra`; salida sin `warning:`.
- Configurar y construir el mismo target con Clang y `-Wall -Wextra`; salida sin `warning:`.
- CI ejecuta builds con `-Werror` en Linux/macOS y `/WX /experimental:c11atomics` en Windows; el build Android valida NDK.
- Ejecutar `bash native/engine/tests/check_realtime.sh` y CI completa.
- Verificar `git diff --check` y límite de LOC.

## 7. Referencias

- [Issue #659 DSP-14](https://github.com/Nicolas11Leon/Tunner/issues/659).
- [ADR-0308](../04_adrs/0308_dsp14_vendor_warning_boundary.md).
- [AGENTS.md](../../AGENTS.md), secciones 4.1 y 5.
