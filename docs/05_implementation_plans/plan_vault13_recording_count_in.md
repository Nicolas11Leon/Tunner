# PLAN-GLOBAL-VAULT13-2026-871 — Conteo previo

- Fase: Fase 4
- Estado: En Progreso
- ADR: N/A; se reutiliza el servicio de retorno.
- Documento funcional: ../03_technical_specifications/vault13_recording_count_in.md

## 1. Alcance
Añadir conteo configurable y persistente al flujo de tomas. Mantener la compensación de latencia existente.

## 2. Dependencias
Dart, Flutter y sintetizador de clics existentes. Sin dependencias nuevas.

## 3. Ejecución
1. Guardar la opción en el proyecto y preparar el prefijo de audio.
2. Retirar el prefijo en la captura compensada.
3. Conectar control, estado y cancelación.
4. Verificar duración, recorte, regresiones y CI.

## 4. Rollback
Revertir el cambio; los proyectos antiguos conservan sus datos.

## 5. Aceptación
- [ ] Conteo de uno o dos compases y opción sin conteo.
- [ ] Toma alineada y cancelación sin archivo durante el conteo.
- [ ] Pruebas y análisis correctos.
