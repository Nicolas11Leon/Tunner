# PLAN-NOTATION-16-CI · Acotar deuda de unidades privadas `part`

Fase 3 · En progreso · 2026-12-11 · Codex · PR #856

## 1. Alcance y objetivos

El refactor del pintor SMuFL divide geometría y pintura en nueve archivos `part of` para preservar el acceso privado a los detalles del painter. El test ARCH-2 afirmaba que no había ninguna directiva `part` en todo `lib/`, condición ya incompatible con esta extracción.

Se cambia la prueba para permitir únicamente esas nueve rutas de presentación y seguir fallando si aparece una directiva fuera de la deuda explícita. No se refactorizan los archivos de producción.

## 2. Dependencias y tecnologías

SDK Flutter fijado por el proyecto; sin dependencias nuevas, FFI ni cambios en audio.

## 3. Ejecución

1. Listar las nueve unidades `part` del painter y SMuFL extraído.
2. Cambiar la aserción global por una comprobación de rutas fuera de la lista permitida.
3. Ejecutar el test ARCH-2 y el test de caché LRU.
4. Relanzar CI.

## 4. Reversión

Revertir la lista de deuda, la aserción y este plan.

## 5. Criterios de aceptación

- Las nueve unidades privadas existentes quedan explícitamente delimitadas.
- Una directiva `part` en otro módulo sigue causando fallo.
- ARCH-2 y la regresión de caché pasan.
