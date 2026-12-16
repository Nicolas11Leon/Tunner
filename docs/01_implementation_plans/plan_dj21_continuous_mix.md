# Plan de implementación de la mezcla continua DJ

- ID: PLAN-F3-DJ21-2026-823
- Fase: 3
- Estado: En progreso
- ADR: [0336](../04_adrs/0336_dj_continuous_mix_validation.md)
- Documento funcional: [DJ-21](../03_technical_specifications/dj21_continuous_mix.md)

## 1. Alcance y objetivos

Validar dos decks durante una sesión virtual prolongada con cambios de BPM, loops y movimientos del crossfader sobre el motor nativo.

## 2. Dependencias y riesgos

Se usan Dart, Flutter y el motor C11 del proyecto. La prueba renderiza sin hardware y sin esperas de reloj. El tiempo de ejecución depende del rendimiento del runner.

## 3. Ejecución

1. Generar señales deterministas para dos decks.
2. Conectar acciones de la consola al servicio y al grafo nativo.
3. Renderizar una sesión prolongada y comprobar energía, finitud y estado.
4. Ejecutar análisis y pruebas de regresión en CI.

## 4. Reversión

Revertir el commit de pruebas sobre la base d897dbdd. La prueba no modifica el procesamiento de producción.

## 5. Aceptación

- [ ] Sesión de dos decks con BPM y loops verificada.
- [ ] Análisis y CI aprobados.
