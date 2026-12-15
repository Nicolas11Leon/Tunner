# Auto-Loop y Loop Roll
- **ID:** DOC-DJ-2026-671
- **Estado:** Review
- **Creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Fase 2
- **Autor:** Equipo Tunner

## 1. Resumen
La consola repite regiones sincronizadas y permite mantener pulsado un roll temporal.
## 2. Fundamento
Una región de b beats a BPM p dura 60000 b / p milisegundos. En compás de cuatro tiempos, 32 compases equivalen a 128 beats. Los frames se obtienen multiplicando los segundos por la frecuencia de muestreo.
## 3. Requisitos
- REQ-01 Seleccionar tamaños por duplicación entre 1/32 y 128 beats.
- REQ-02 Repetir una región desde el punto cuantizado y limitarla al final de pista.
- REQ-03 Mientras se mantiene el roll, avanzar una posición temporal independiente y restaurarla al liberar.
- REQ-04 Conservar el bucle previo al terminar el roll.
## 4. Arquitectura
El dominio calcula los límites. El motor reproduce regiones de buffers y el trabajador de archivos limita sus lecturas a la región. El adaptador convierte milisegundos a frames. La presentación gestiona pulsación y liberación.
## 5. Rendimiento
La repetición nativa evita depender del temporizador visual de 33 ms. El trabajador de archivos conserva sus buffers acotados. La precisión de cambios de región durante la reproducción depende del vaciado del buffer de streaming.
## 6. Validación
- [ ] Probar extremos, cuantización y límites.
- [ ] Probar reproducción y liberación con y sin bucle previo.
- [ ] Probar streaming y controles en CI.
## 7. Referencias
[ADR-0334](../04_adrs/0334_dj_loop_regions.md), [UC-821](../02_use_cases/821_uc_dj05_loop_roll.md).
