# Plan QA-13: distribución verificable

- **ID:** PLAN-GLOBAL-QA13-2026-01
- **Fase:** Global
- **Estado:** En Progreso
- **ADR:** N/A
- **Documento:** [Especificación](../03_technical_specifications/qa13_release_signing.md)

## 1. Alcance
Configurar firma Android, empaquetar Linux y verificar firmas antes de publicar.

## 2. Dependencias
Flutter fijado en CI, Android SDK, GPG y herramientas AppImage con SHA256 fijado. Las claves de distribución se proporcionan mediante secretos.

## 3. Ejecución
1. Configurar firma Android con validación de certificado.
2. Crear AppImage y firmar paquetes Linux.
3. Bloquear publicación ante artefactos o firmas inválidos.
4. Validar con claves efímeras y documentar configuración de producción.

## 4. Rollback
Revertir el cambio de workflow y configuración Gradle sobre 4787f086. No rotar ni eliminar claves existentes.

## 5. Criterios de aceptación
- [ ] Pruebas de empaquetado y verificación aprobadas.
- [ ] Publicación de distribución verificada con claves autorizadas.
