# TUNER-09: compuerta adaptativa

- ID: DOC-TUNER-2026-825
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
El worker estima el ruido de fondo durante ventanas sin tono confirmado y
ajusta el umbral de aceptación de tono y acorde.

## 2. Fundamento
Para RMS normalizado r, el piso n sigue n' = n + (r-n)(1-exp(-dt/tau)).
Se limita r a 2n para impedir que un transitorio eleve el piso de golpe.
El umbral de apertura es max(umbral calibrado, 2.2n); el cierre usa 0.8
del umbral para evitar oscilaciones. El factor 2.2 equivale a 6.85 dB de
margen (20 log10 2.2). Se usa tau de 1.5 s al subir y 0.3 s al bajar:
la subida lenta protege ataques y la bajada rápida recupera sensibilidad.

## 3. Requisitos
- REQ-01: actualizar solo en ventanas sin tono confirmado.
- REQ-02: mantener histéresis y límites de la calibración.
- REQ-03: ignorar entradas no finitas y reiniciar al cambiar configuración.

## 4. Diseño
Una clase de dominio mantiene el piso y el estado. El pipeline pasa RMS,
duración del salto y presencia de tono del estimador. La interfaz recibe los
resultados existentes. El ruido tonal indistinguible de una nota requiere
calibración o aislamiento acústico adicional.

## 5. Rendimiento
O(1) de memoria y trabajo por ventana; una exponencial durante adaptación.
No se añaden hilos ni asignaciones proporcionales al audio.

## 6. Validación
Pruebas con ruido sintético, tono sostenido, transitorios y saltos de tiempo.
Análisis estático y regresiones del pipeline en CI.

## 7. Referencias
[Perfil de calibración](../../lib/features/tuner/domain/microphone_calibration_models.dart).
