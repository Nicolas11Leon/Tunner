# Plan VAULT-11: caché de formas de onda

- ID: PLAN-F3-VAULT-2026-830
- Fase: 3
- Estado: En Progreso
- ADR: N/A; se utiliza el contrato de archivos existente.
- Documento funcional: [Especificación](../03_technical_specifications/vault11_waveform_cache.md)

## 1. Alcance
Evitar repetir el cálculo de picos de activos antiguos al abrir la bóveda. Reutilizar los picos del catálogo y guardar los faltantes en una caché de disco versionada.

## 2. Dependencias
Dart y repositorio de archivos existentes. Sin dependencias nativas nuevas.

## 3. Ejecución
1. Definir clave y validación de entradas.
2. Consultar caché antes de calcular picos ausentes.
3. Guardar los resultados y probar aciertos, fallos e invalidación.
4. Ejecutar análisis y regresiones.

## 4. Rollback
Revertir la integración y eliminar los archivos de caché; las fuentes y el catálogo conservan su formato.

## 5. Aceptación
Una segunda apertura reutiliza los picos guardados. Los cambios de identidad de fuente invalidan la entrada y los errores de disco permiten continuar.
