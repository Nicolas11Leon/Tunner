# DOC-PEDAGOGY-2026-20: Validación del flujo guiado

- Estado: Review
- Creación y modificación: 2026-12-11
- Fase: Global
- Autor: Codex

## 1. Resumen ejecutivo
Una prueba de widgets integrada sigue una lección desde el catálogo hasta su finalización para detectar rupturas entre interfaz, sintetizador y evaluación.

## 2. Contexto y fundamento
Las pruebas aisladas no garantizan que la selección, la referencia sonora y las muestras evaluadas formen una sesión coherente. Se usa la ecuación de desviación en cents c=1200 log₂(f/f₀), con muestras tonales controladas y una muestra incorrecta.

## 3. Especificación funcional
REQ-01: iniciar desde catálogo y reproducir el tono objetivo a través del contrato del sintetizador. REQ-02: evaluar notas incorrectas y correctas, avanzar todos los pasos y verificar el estado y mensaje final. REQ-03: evitar hardware real mediante adaptadores falsos explícitos; no se afirma validación acústica de dispositivo.

## 4. Diseño técnico
Dominio y controlador reales procesan lección y muestras; la presentación real se monta en el harness de Flutter. El micrófono y el sintetizador se sustituyen en los límites de infraestructura. No hay cambios de arquitectura.

## 5. Rendimiento
No se mide latencia, CPU ni reproducción audible. La prueba no cubre la aplicación completa ni un dispositivo. La vista presenta un mensaje de finalización, pero no expone el reporte cuantitativo; se comprueban los datos de precisión y notas en el estado del controlador. No hay bucles de espera activa en producción.

## 6. Pruebas y validación
Ejecutar la prueba integrada y la suite existente de lecciones; ejecutar análisis estático cuando el entorno lo permita.

## 7. Referencias
[Flutter widget testing](https://docs.flutter.dev/cookbook/testing/widget/introduction); issue #772.
