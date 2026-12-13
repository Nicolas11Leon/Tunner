# Plan ARCH-16: lecturas locales desde presentación

- **ID del Plan:** PLAN-FASE1-ARCH-2026-640
- **Título de la Implementación:** Delegar lectura de archivos de usuario a puertos de dominio
- **Fase del Proyecto:** Fase 1
- **Estado:** Validación local completada; CI de la actualización pendiente
- **ADR Relacionado:** [ADR-0301](../04_adrs/0301_presentation_file_reads_via_gateway.md)
- **Documento Funcional Base:** [DOC-ARCH-16](../03_technical_specifications/arch16_presentation_file_reads.md)

## 1. Alcance y objetivos

Retirar `dart:io` y las llamadas `File.readAsBytes` de controles de DJ y selección SoundFont. Preservar los flujos actuales de importación delegando las lecturas de rutas en `IStudioFileBytesReader`, que implementan los gateways de infraestructura.

Incluye `DjVmTrackLoaderController`, `DjDeckPayloadLoader` e `InstrumentSoundFontSelectorModal`. No modifica adaptadores de infraestructura ni lecturas relativas ya atendidas por `StudioFileSystemRepository`.

## 2. Dependencias y tecnología

- Reutilizar `IPlatformFileGateway` y la capacidad opcional `IStudioFileBytesReader` existente.
- No agregar paquetes, canales de plataforma ni un puerto duplicado.
- Los bytes siguen en memoria y la UI no obtiene acceso a filesystem o APIs de plataforma.

## 3. Pasos

1. Consultar primero el repositorio del workspace para rutas relativas existentes.
2. Para rutas entregadas por selector o drag-and-drop, solicitar bytes al gateway cuando implemente `IStudioFileBytesReader`.
3. Mantener el estado vacío/fallback actual cuando el gateway no pueda leer la ruta; mostrar diagnóstico en el selector SF2.
4. Agregar pruebas con gateways fake para bytes disponibles, capacidad ausente y lectura vacía/error, tanto en selección SF2 como en drop path-only del deck DJ.
5. Ejecutar analyzer, suites DJ/SF2, frontera de imports y CI.

## 4. Estrategia de rollback

Revertir el PR si un gateway de plataforma no entrega los mismos bytes que la lectura anterior. Las fachadas y firmas públicas se mantienen.

## 5. Criterios de aceptación

- [x] Ningún archivo de `features/**/presentation` incluido importa `dart:io` o lee `File` directamente.
- [x] Las rutas de audio y SF2 mantienen sus datos y estados de error/fallback.
- [x] Pruebas usan gateways fake, sin filesystem real.
- [x] El test integrado de drag-and-drop verifica que un payload solo con `filePath` delega en el gateway y no crea una pista con audio ficticio si no hay bytes.
- [ ] Analyzer, regresiones focalizadas, arquitectura/Tarjan y CI pasan.
- [x] ADR, especificación técnica y UC con diagramas están completos; ningún archivo fuente modificado supera 700 LOC.
