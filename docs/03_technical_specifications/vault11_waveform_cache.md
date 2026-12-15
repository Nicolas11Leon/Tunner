# VAULT-11: caché de miniaturas de forma de onda

- ID: DOC-VAULT-2026-830
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
La bóveda reutiliza los picos guardados en el catálogo. Para activos antiguos sin picos, una entrada pequeña en disco evita repetir el cálculo al reabrir.

## 2. Contexto y fundamento
Cada pico representa el máximo absoluto de un intervalo de muestras. El cálculo recorre las muestras; guardar el resultado reduce ese trabajo en aperturas posteriores.

## 3. Requisitos
REQ-01: preferir picos válidos del catálogo. REQ-02: consultar una entrada versionada para picos ausentes. REQ-03: invalidar cuando cambia la identidad del activo. REQ-04: tolerar entradas corruptas y errores de escritura.

## 4. Diseño
Dominio: activos inmutables. Datos: caché mediante el repositorio de archivos y cálculo con el códec existente. Presentación: restauración de picos antes de notificar el catálogo. El audio de archivo sin PCM conserva sus metadatos y su análisis de importación.

## 5. Rendimiento
Los aciertos leen únicamente los picos de la entrada; el coste de cálculo es lineal en muestras cuando falta la entrada. No se añaden copias de PCM a la caché.

## 6. Validación
Probar aciertos sin cálculo, cambios de identidad, datos corruptos y errores de almacenamiento. Ejecutar regresiones de persistencia.

## 7. Referencias
[Catálogo](../../lib/features/media_vault/domain/media_vault_catalog_codec.dart) y [códec WAV](../../lib/core/audio/domain/canonical_wav_codec.dart).
