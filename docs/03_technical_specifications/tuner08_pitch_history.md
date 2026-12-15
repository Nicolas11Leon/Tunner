# DOC-TUNER-2026-08: Historial de desviación tonal

## Metadatos
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Fase 1
- Autor: Mantenedor

## 1. Resumen
La gráfica permite observar ataque, caída y vibrato a partir de las lecturas del afinador.

## 2. Fundamento
La desviación en cents es 1200 log2(f/f_objetivo). El eje horizontal representa segundos transcurridos y el vertical muestra de -50 a +50 cents; se recortan los valores fuera del rango visible.

## 3. Requisitos
- REQ-01: permitir una ventana de 1 a 10 segundos.
- REQ-02: interrumpir el trazo en silencio o cambio de nota.
- REQ-03: congelar la gráfica al detener la escucha y permitir limpiarla.

## 4. Diseño
El dominio conserva muestras temporales de tamaño acotado. Al reiniciar la escucha se inicia un historial nuevo. La vista muestrea como máximo a 30 Hz mediante el reloj de animación y solo pinta mientras está activa. El reloj monotónico evita saltos de hora del sistema.

## 5. Rendimiento
Diez segundos a 30 muestras/s requieren aproximadamente 302 entradas. La pintura se limita a 30 Hz. Una separación superior a 100 ms, equivalente a tres periodos de muestreo, interrumpe el trazo.

## 6. Validación
Pruebas del recorte temporal, silencios, notas y configuración; análisis y CI.

## 7. Referencias
UC-853 y UC-23.
