# Especificación técnica — QA-11 Release semántico

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-11-2026-01`
- **Título Oficial:** Releases semánticos por promoción a main
- **Estado:** Review
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen Ejecutivo

El flujo crea un release de Tunner cuando una promoción desde `qa` se fusiona a `main`. La versión se calcula desde el último tag estable y las notas se generan con GitHub desde ese tag. El release usa el mismo SHA promovido que compila el pipeline multiplataforma existente.

## 2. Contexto del Problema y Justificación

El repositorio tiene un workflow que compila artefactos cuando recibe tags, pero la promoción `qa` → `main` no calcula versiones ni genera notas automáticamente. Además, el job actual de publicación usa `always()`, lo que permitiría publicar pese a fallos en dependencias requeridas.

## 3. Especificación Funcional

- **REQ-01:** Ejecutar solo ante `pull_request` cerrado y fusionado, con base `main` y rama origen `qa` del mismo repositorio.
- **REQ-02:** Interpretar una de las etiquetas `semver:major`, `semver:minor` o `semver:patch` en el PR de promoción; sin etiqueta, incrementar patch.
- **REQ-03:** Rechazar etiquetas SemVer incompatibles o versiones previas que no sean SemVer estable.
- **REQ-04:** Crear un release con notas generadas desde el tag estable anterior, apuntando al SHA de merge.
- **REQ-05:** Ejecutar el workflow multiplataforma reutilizable usando el tag calculado.
- **REQ-06:** La publicación del release requiere que terminen con éxito los builds obligatorios.
- **REQ-07:** El workflow es idempotente ante reintentos sobre un SHA que ya tiene un tag estable.

### Casos de Error

- PR no fusionado o procedente de otra rama: workflow no ejecuta jobs de publicación.
- Varias etiquetas de bump: el job falla antes de crear un tag o release.
- Tag anterior malformado: el job falla y reporta el valor encontrado.
- Build obligatorio fallido: el release permanece sin publicar.

## 4. Diseño Técnico

### 4.1 Dominio

No se añaden entidades de dominio. La regla de incremento SemVer vive en el workflow y se cubre con verificaciones de script.

### 4.2 Infraestructura

Un workflow de promoción obtiene los tags disponibles, valida el último SemVer estable, calcula el siguiente tag con `scripts/next_semver.sh`, crea las notas con GitHub CLI y llama al workflow de release mediante `workflow_call`. Los jobs de build hacen checkout del tag calculado. El workflow de release conserva sus disparadores por tag y despacho manual.

Las tres etiquetas semver se registran en el repositorio para que los mantenedores puedan seleccionarlas en el PR de promoción. El workflow rechaza más de una etiqueta `semver:*` o una etiqueta con un valor no reconocido.

Los permisos se limitan a `contents: write` y `pull-requests: read`. No se usan tokens personales ni dependencias externas nuevas.

### 4.3 Presentación

No aplica.

## 5. Rendimiento

El costo de ejecución es acotado a una consulta de tags, creación de release y builds multiplataforma ya existentes. No afecta CPU, memoria o latencia de la aplicación.

## 6. Plan de Pruebas y Validación

- Validar sintaxis de workflows YAML y expresiones.
- Probar la función de incremento para patch, minor, major y entradas inválidas con `scripts/tests/next_semver_test.sh`.
- Verificar que el checkout use el tag/commit calculado.
- Ejecutar análisis y pruebas de repositorio relevantes.

## 7. Referencias

1. [GitHub Actions: reutilización de workflows](https://docs.github.com/actions/using-workflows/reusing-workflows)
2. [GitHub Actions: evento pull_request](https://docs.github.com/actions/using-workflows/events-that-trigger-workflows#pull_request)
