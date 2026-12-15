# DOC-QA01-2026-03 — Cobertura del Rack y del teclado de lecciones

- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor de Tunner

## 1. Resumen ejecutivo
Ampliar las pruebas del Rack y del teclado virtual de lecciones sin modificar su comportamiento.

## 2. Contexto y fundamento
El informe LCOV señala líneas sin ejecutar en el controlador de dominio. La cobertura es la proporción de líneas ejecutables con al menos una ejecución.

## 3. Requisitos
Cubrir rutas válidas y rechazadas del Rack, además de pulsación, liberación y cierre del teclado virtual. No declarar alcanzado el 90% global con una medición parcial.

## 4. Diseño
Las pruebas usan los contratos de dominio, el bus en memoria y un modelo de lección simulado. No se introducen dependencias de hardware.

## 5. Rendimiento
Las pruebas son deterministas y no requieren temporizadores de audio.

## 6. Validación
El informe de CI de #1006 registra 71.609/81.828 líneas de core y features (87,512%). La unión por archivo y línea con las pruebas nuevas añade 137 líneas del teclado y 5 del controlador del Rack: 142 líneas estimadas. La cifra definitiva corresponde al siguiente informe global de CI.

## 7. Referencias
Issue #810 y controlador modular headless.

## Corrección de CI Android
Las respuestas HTTP 429 de Maven Central impidieron descargar Kotlin y ASM. CI habilita el espejo de Google Cloud antes de Maven Central; las fuentes habituales permanecen como respaldo. La compilación Android local con el espejo terminó correctamente.
