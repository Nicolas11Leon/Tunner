# Plan TUNER-01: interpolación y estabilidad

- **ID:** PLAN-GLOBAL-DSP-2026-693
- **Fase:** Global
- **Estado:** En progreso
- **ADR:** N/A, sin cambio arquitectónico ni dependencias
- **Documento base:** [Especificación](../03_technical_specifications/tuner_01_subcent_precision.md)

## 1. Alcance y objetivos

Medir y mejorar la estimación MPM submuestra y el jitter de una señal sostenida, sin prometer una tolerancia universal no demostrada. Incluye dominio DSP y pruebas sintéticas; excluye YIN, que no está conectado, y cambios en captura o interfaz.

## 2. Dependencias y tecnologías

Usar SDK y dependencias existentes, sin FFI ni paquetes nuevos. Evaluar el coste de cualquier cambio por estimación y preservar el procesamiento fuera de la UI.

## 3. Ejecución

1. Medir error y dispersión de la implementación actual con señales periódicas deterministas y ruido.
2. Documentar derivación y límites; modificar solo si la mejora es verificable y no degrada la selección de tono.
3. Agregar regresiones que distingan exactitud de estabilidad y cubran tasas y registros relevantes.
4. Ejecutar pruebas acústicas, suite y análisis; registrar los resultados y limitaciones.

## 4. Rollback

Base `bc05b08561523ed87d32289b8a340230e8eec96f`; revertir el commit del cambio si aparecen regresiones.

## 5. Aceptación

Pruebas sintéticas reproducibles, regresiones y análisis satisfactorios; límites de 0,2 cents expresados únicamente para condiciones medidas. La aprobación de mantenedor y las pruebas de hardware corresponden a la revisión posterior.

## 6. Resultado provisional y trabajo pendiente

El [spike 006](../spikes/006_tuner_01_subcent_baseline.md) cuantifica precisión, cadencia y respuesta de filtros temporales. Las variantes ensayadas no satisfacen simultáneamente la meta de ±0,2 cents y respuesta sub-10 ms; quedan pendientes alternativas DSP, escenarios de cambio gradual y mediciones de hardware. La ventana actual necesita 85,33 ms para acumularse a 48 kHz y el salto es 10,67 ms. No se considera completado el issue ni se incorpora el filtro experimental.

## 7. Ampliación autorizada: estabilidad configurable

Se añade un ajuste avanzado persistido de constante temporal en milisegundos, con valor por defecto 0 ms que conserva la salida actual. Presets propuestos: respuesta directa (0), moderado (50), estable (150) y personalizado (0–500). El suavizado opera en log-frecuencia sobre resultados MPM válidos, se reinicia ante ausencia de tono o cambio grande y nunca usa el prototipo de fase. La constante se aplica en tiempo real en el Isolate mediante la configuración de filtro existente. Se medirán adquisición y escalones con las mismas condiciones de señal, sin afirmar una precisión de ruido no verificada. Ver UC y ADR asociados. La respuesta de seguimiento no se garantiza <10 ms; la geometría y cadencia de MPM no cambian.

## 8. Validación de los perfiles

Las mediciones de adquisición, estabilidad y escalón de los tres presets y del extremo personalizado se detallan en el spike 006. La primera salida medida es 42,67 ms; el caso 500 ms supera ±0,2 cents durante el intervalo 1–3 s, y todos los perfiles superan ±0,2 cents en el ensayo con SNR 30 dB. El criterio de precisión se limita por tanto a los ensayos explícitos, no es una garantía general.
