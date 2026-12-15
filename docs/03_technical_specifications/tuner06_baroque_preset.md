# DOC-TUNER-2026-006 — Referencia rápida a 415 Hz

- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenedor de Tunner

## 1. Resumen ejecutivo
El selector de referencia A4 incorpora un acceso directo a 415 Hz.

## 2. Contexto y fundamento
El rango continuo ya admite 415–466 Hz. A=415 Hz es una convención moderna habitual para conjuntos de música antigua; las alturas históricas variaban. Un semitono bajo 440 Hz equivale a 440 × 2^(-1/12) ≈ 415,30 Hz.

## 3. Especificación
REQ-01: Mostrar el preset 415 Hz junto a los existentes.
REQ-02: Seleccionarlo actualiza la referencia por el controlador existente.
El deslizador y los límites conservan su comportamiento.

## 4. Diseño
Dominio e infraestructura conservan sus contratos. La presentación agrega una opción al selector y reutiliza setReferencePitch.

## 5. Rendimiento
La opción se construye con los demás presets; no modifica el procesamiento de audio.

## 6. Validación
Verificar la visualización, selección y actualización de la referencia mediante pruebas de widget y ejecutar el análisis y las pruebas de CI.

## 7. Referencias
- Schola Cantorum Basiliensis: https://www.forschung.schola-cantorum-basiliensis.ch/en/forschung/ina-lohr-project/smith-low-pitch.html
