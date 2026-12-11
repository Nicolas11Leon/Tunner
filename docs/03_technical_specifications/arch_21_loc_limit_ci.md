# Verificación de límite de LOC para archivos fuente modificados

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-21`
- **Título Oficial:** `Verificación automática del límite de 700 LOC en cambios fuente`
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-11`
- **Última Modificación:** `2026-12-11`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Este documento define una compuerta automática que mide el tamaño de cada archivo de código fuente añadido, modificado o renombrado en una solicitud de cambios. Archivos de documentación y recursos no fuente quedan fuera del análisis.

La regla aplica el máximo inclusivo de 700 líneas a la versión propuesta del archivo. Se ejecuta en CI y puede ejecutarse localmente antes del commit, ayudando a frenar la introducción de nuevos archivos monolíticos sin obligar a reformar deuda histórica no tocada.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

ARCH-10 estableció el límite de 700 LOC para unidades fuente. Su test existente verifica conjuntos seleccionados, pero no cubre automáticamente todo cambio fuente que entra en cada PR. La validación debe ser incremental para que archivos preexistentes grandes no tocados no bloqueen cambios independientes.

### 2.2 Fundamento Teórico / Físico / Musical

LOC se define aquí como el número de líneas físicas devueltas por el equivalente de `splitlines()` de Python. La comparación es inclusiva: 700 cumple; 701 incumple. No se usa umbral acústico ni fórmula musical.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El chequeo recibe refs base y head y examina la diferencia de tres puntos correspondiente al PR.
- **REQ-02:** Se comprueban únicamente extensiones de código reconocidas dentro de `lib/`, `test/`, `integration_test/`, `scripts/`, `native/` y `packages/`.
- **REQ-03:** Cada archivo fuente resultante con hasta 700 líneas pasa; un archivo con más de 700 produce fallo con ruta, conteo y límite.
- **REQ-04:** Renombres examinan la ruta nueva; eliminaciones se omiten; archivos no fuente y documentación se omiten.
- **REQ-05:** La CI obtiene el ref base y ejecuta la verificación en PRs hacia ramas ya cubiertas por el workflow.
- **REQ-06:** Un comando local permite usar las mismas reglas contra dos refs.
- **REQ-07:** Las refs CLI se limitan a sintaxis simple (letras, dígitos, `_`, `.`, `/`, `-`; sin prefijo `-`, secuencias `..`, `//` ni expresiones `@{`), se resuelven a objetos commit con `git rev-parse --end-of-options` y solo los SHA resultantes llegan al refspec de diff.

### 3.2 Casos de Borde y Condiciones de Error

- Las rutas se parsean desde salida NUL de Git para soportar espacios y caracteres especiales.
- No se intenta abrir una ruta eliminada ni el nombre previo de un renombre.
- Un cambio sin archivos fuente elegibles termina correctamente e informa que no hay archivos que medir.
- Ref inválida, no resoluble a commit, Git fallido o archivo candidato no disponible termina con error explícito, no con éxito silencioso.
- Submódulos, binarios y extensiones no reconocidas no se cuentan como archivos fuente.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No se modifica el dominio musical. La regla pertenece a las herramientas de calidad del repositorio.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

`scripts/check_loc_limit.py` usa Python estándar y Git CLI. `validate_revision` limita la sintaxis de refs aceptadas; `git rev-parse --verify --end-of-options` las resuelve a SHA de commit antes de construir el refspec. Así los argumentos del usuario no se reevalúan como opciones de `git diff`. `git diff --name-status -z` detecta estados y rutas; el contenido se lee como UTF-8 tolerante a errores y se cuentan líneas físicas. No se añaden dependencias ni datos de audio.

### 4.3 Capa de Presentación (Presentation Layer)

No aplica. GitHub Actions muestra el error de la compuerta de calidad con rutas afectadas.

## 5. Criterios de Rendimiento y Benchmarking

El análisis es lineal en el tamaño de la diferencia y en los bytes de los archivos elegibles. Solo se leen archivos fuente modificados; no se escanea el repositorio completo. No impacta latencia, CPU en reposo o memoria del producto.

## 6. Plan de Pruebas y Validación (QA)

- [x] Verificar archivo fuente de 700 líneas (aceptado) y 701 (rechazado).
- [x] Verificar renombre, eliminación y documentación; una ruta con espacios se manejó correctamente.
- [x] Verificar salida segura para rutas con espacios.
- [x] Ejecución CLI sin archivos candidatos y `git diff --check`.

## 7. Referencias Técnicas y Bibliografía

1. `docs/03_technical_specifications/DOC_A2_US_8_4_god_classes_atomization.md` (ARCH-10).
2. `docs/04_adrs/0291_arch21_loc_limit_changed_sources_ci.md`.
3. Git diff: opciones `--name-status` y `-z`.
