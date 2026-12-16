# PLAN-GLOBAL-TUNER-2026-02: Filtro pasa-banda

- Fase: Global
- Estado: En progreso
- ADR: N/A, sin cambio arquitectónico ni dependencia
- Documento base: [Especificación](../03_technical_specifications/tuner_02_pasabanda.md)

## 1. Alcance y objetivos
Atenuar interferencia fuera de la tesitura antes de MPM mediante filtrado local. Incluye dominio y pruebas; excluye modificaciones de UI y selección de instrumentos.

## 2. Dependencias y tecnologías
Dart/Flutter existentes; sin dependencias nuevas ni FFI. Riesgo: atenuación de armónicos y coste adicional lineal por muestra.

## 3. Ejecución
1. Implementar secciones biquad con memoria constante y reinicio ante cambios.
2. Integrar tras acondicionamiento, antes de ventana MPM.
3. Probar respuesta frecuencial, bypass, reinicios y regresión de pitch; ejecutar análisis y pruebas disponibles.
4. Registrar limitaciones de rendimiento y revisión.

## 4. Rollback
Revertir el commit a partir de 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Aceptación
Filtros y pruebas verificadas; cero ciclos nuevos; revisión del mantenedor antes del merge.
