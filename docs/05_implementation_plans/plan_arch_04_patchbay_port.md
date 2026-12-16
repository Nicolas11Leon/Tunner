# Plan ARCH-04: puerto de audio del patchbay

- **ID:** PLAN-P0-ARCH-04-2026
- **Fase:** P0; **Estado:** En progreso
- **ADR:** [Puerto de audio](../04_adrs/arch_04_patchbay_port.md)
- **Documento funcional:** [Especificación](../03_technical_specifications/arch_04_patchbay_port.md)

## 1. Alcance y objetivos
Eliminar las dependencias de infraestructura y de `features` del dominio del patchbay mediante un puerto y un adaptador. Mantener el comportamiento existente y la inyección opcional. No se modifica el reloj ni la matriz de audio.

## 2. Dependencias y tecnologías
Dart del proyecto, sin nuevas bibliotecas, FFI ni trabajo adicional en el bucle de audio. El adaptador usa las implementaciones nativas existentes.

## 3. Ejecución
1. Definir contrato de dominio y sustituir llamadas directas.
2. Adaptar motor y matriz desde datos, preservando disponibilidad y conversión de ganancia.
3. Probar el enrutamiento, ganancia, mute y ausencia de backend.
4. Ejecutar análisis y pruebas disponibles, además de revisar el grafo de imports.

## 4. Rollback
Revertir el commit de esta historia sobre la base qa. No existe migración persistente.

## 5. Aceptación
Dominio sin imports de data/infrastructure, regresiones verdes y sin ciclos nuevos. La aprobación para integración corresponde al mantenedor.
