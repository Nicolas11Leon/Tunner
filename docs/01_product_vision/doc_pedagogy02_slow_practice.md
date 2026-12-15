# Práctica lenta automática

- ID: DOC-PEDAGOGY-2026-02
- Estado: Review
- Fecha: 2026-12-15
- Fase: Fase 3
- Autor: Mantenedor

## 1. Resumen
El estudiante repite la obra desde el 60% del tempo objetivo y aumenta gradualmente tras tres ejecuciones limpias consecutivas.

## 2. Contexto y fundamento
La reducción de tempo permite trabajar precisión antes de aumentar velocidad. Cada etapa usa `round(BPM objetivo × porcentaje / 100)`, con porcentajes 60, 70, 80, 90 y 100 y el mínimo del transporte de 20 BPM.

## 3. Especificación
Una ejecución completa con notas evaluadas, todas acertadas y puntuación global de al menos 90 cuenta como limpia. Una ejecución fallida reinicia la cuenta. Al llegar al objetivo se conserva el tempo. Detener el modo restaura el objetivo.

## 4. Diseño
Dominio: progresión pura. Presentación: el transporte aplica el tempo en límites de obra. Datos: reutiliza los informes existentes.

## 5. Rendimiento
Una evaluación por ejecución; sin trabajo adicional en el hilo de audio.

## 6. Validación
Pruebas de etapas, reinicio y límites; análisis y puertas de arquitectura.

## 7. Referencias
ADR 0353 y contrato de informes de práctica.

### Integración
La rutina de calentamiento se delega a un controlador dedicado para mantener el límite de tamaño del controlador del metrónomo. Conserva el temporizador y los callbacks existentes.
