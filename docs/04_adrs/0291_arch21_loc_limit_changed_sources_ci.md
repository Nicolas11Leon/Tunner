# ADR-0291: Verificación incremental del límite de 700 LOC

- **Estado:** Aceptado
- **Contexto:** ARCH-10 define un máximo de 700 LOC, pero una verificación global heredaría deuda no relacionada y el test existente solo cubre un conjunto de rutas específico. ARCH-21 requiere extender la política a archivos fuente modificados por PR.
- **Decisión:** Usar un script Python estándar que evalúa el diff base...head en CI. Filtrar por extensiones fuente reconocidas, omitir eliminaciones y medir la ruta de destino en renombres. Aplicar conteo físico de líneas con umbral inclusivo `<= 700`. Proporcionar también una interfaz CLI para ejecución local. Resolver refs de entrada a SHA commit con `git rev-parse --end-of-options` antes de pasarlas a `git diff`, para que valores CLI no puedan convertirse en opciones Git.
- **Consecuencias:** Los PRs fallan únicamente por archivos fuente elegibles cambiados que superen el tope, sin hacer refactor global. El script usa Git y Python ya disponibles en runner, sin dependencias adicionales. La lista de extensiones define explícitamente qué se considera fuente y debe actualizarse al incorporar nuevos lenguajes.
