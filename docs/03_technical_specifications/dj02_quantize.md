# Cuantización de cues y loops
- **ID del Documento:** DOC-DJ-2026-668
- **Título Oficial:** Cuantización al beatgrid
- **Estado:** Review
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen ejecutivo
El modo Quantize ajusta las posiciones de cues y comienzos de loops a pulsos de la cuadrícula del deck.

## 2. Contexto y fundamento
Una posición libre puede quedar entre pulsos. Con período P = 60000 / BPM y origen o, el índice más cercano es round((t − o) / P). Se limita el índice a los pulsos dentro de la pista. Los tiempos son de pista y no dependen de la velocidad de reproducción.

## 3. Especificación funcional
- REQ-01 permite activar Quantize por deck, inicialmente desactivado.
- REQ-02 ajusta la posición al crear o disparar un cue y al iniciar un loop.
- REQ-03 conserva los cues almacenados cuando se disparan con cuantización.
- Si la cuadrícula es inválida o no contiene pulsos dentro de la pista, se conserva la posición limitada al archivo.

## 4. Diseño técnico
El dominio calcula la posición en tiempo de pista. El ViewModel comunica los cambios de posición al reproductor. La interfaz expone el modo en ambos decks. Los disparos son inmediatos hacia el destino cuantizado y dependen de la latencia del reproductor.

## 5. Rendimiento
La búsqueda es de tiempo y memoria constantes. No se añaden temporizadores ni trabajo al callback de audio.

## 6. Pruebas y validación
- [x] Verificar origen, límites, modo desactivado y tempos inválidos.
- [x] Verificar independencia de decks y comunicación de seeks.
- [ ] Ejecutar análisis y controles de CI.

## 7. Referencias
[ADR-0330](../04_adrs/0330_dj_quantize.md) y [UC-817](../02_use_cases/817_uc_dj02_quantize.md).
