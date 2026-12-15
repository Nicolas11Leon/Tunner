# Edición manual del beatgrid
- **ID del Documento:** DOC-DJ-2026-669
- **Título Oficial:** Edición manual del beatgrid
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen ejecutivo
Cada deck permite corregir su cuadrícula de pulsos durante la sesión. La edición mantiene intacta la velocidad de reproducción.

## 2. Contexto y fundamento
Una introducción libre puede desplazar el primer pulso respecto al inicio del archivo. Para una cuadrícula uniforme, el pulso n ocurre en t(n) = o + n × 60000/B milisegundos, donde o es el origen y B los BPM. La fase es la parte fraccionaria de (t − o)/(60000/B). Se asumen cuatro pulsos por compás para resaltar el primer tiempo.

## 3. Especificación funcional
- REQ-01 permite editar BPM y origen en milisegundos y aplicar o cancelar.
- REQ-02 permite desplazar el origen y multiplicar o dividir los BPM por dos.
- REQ-03 estima BPM mediante la mediana de intervalos entre pulsaciones y ancla el origen a la posición de la pista en la primera pulsación de la serie.
- REQ-04 refleja el origen y los BPM en las líneas y el indicador de fase.
- Las entradas no finitas o fuera de 20 a 400 BPM se rechazan. Una pausa superior a dos segundos reinicia la captura de pulsaciones. El origen admite hasta 24 horas en valor absoluto para limitar errores de entrada. El rango cubre tempos de mezcla habituales y evita intervalos extremos en la interfaz.

## 4. Diseño técnico
El modelo y el cálculo de pulsaciones son Dart puro. El estado pertenece al deck y se reinicia al cargar otra pista. La interfaz edita un borrador y confirma mediante el ViewModel. El pintor calcula las posiciones en tiempo de pista. No se modifica la reproducción ni la infraestructura de audio.

## 5. Rendimiento
El cálculo de fase es constante. El pintor limita las líneas por resolución horizontal. La mediana opera sobre una ventana corta de pulsaciones, fuera del hilo de audio.

## 6. Pruebas y validación
- [x] Probar origen, fase, escala, límites y reinicio de pulsaciones.
- [x] Probar independencia de decks y reinicio al cargar.
- [ ] Ejecutar pruebas de presentación, análisis y CI.

## 7. Referencias
[ADR-0329](../04_adrs/0329_dj_beatgrid.md) y [caso de uso](../02_use_cases/816_uc_dj01_beatgrid.md).
