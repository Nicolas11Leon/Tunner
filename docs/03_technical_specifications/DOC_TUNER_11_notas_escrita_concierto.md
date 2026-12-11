# Lectura de nota escrita y de concierto para instrumentos transpositores

## Metadatos del Documento
- **ID del Documento:** `DOC-TUNER-2026-011`
- **Título Oficial:** Lectura dual de afinación para instrumentos transpositores
- **Estado:** Review
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner

## 1. Resumen Ejecutivo
El afinador relaciona el sonido captado por el micrófono con la nota que el músico lee en su partitura. Para instrumentos transpositores, la pantalla profesional muestra la nota escrita y, en paralelo, la nota de concierto detectada. La conversión reutiliza el servicio de transposición existente. Frecuencia, cents y afinación continúan referidos al sonido captado.

## 2. Contexto del Problema y Justificación Teórica
### 2.1 Planteamiento del Problema
La barra persistente profesional identifica la nota escrita pero no etiqueta de manera visible junto a ella la lectura de concierto.
### 2.2 Fundamento Musical
El desplazamiento cromático entre nota escrita y sonido se expresa en semitonos enteros: `concertMidi = writtenMidi + t`; su inversa es `writtenMidi = concertMidi - t`. Los perfiles definen Bb `t=-2`, Eb `t=-9`, F `t=-7`, G `t=-5`. Así, Do4 escrito suena Sib3 en Bb, Mib3 en Eb, Fa3 en F y Sol3 en G. Son desplazamientos cromáticos descendentes.

## 3. Especificación Funcional Detallada
### 3.1 Comportamiento y requerimientos
- **REQ-01:** La barra persistente profesional presenta nota escrita y nota detectada a tono de concierto cuando el perfil es transpositor.
- **REQ-02:** La nota escrita se obtiene de `InstrumentTranspositionService` y los semitonos enteros del perfil activo.
- **REQ-03:** Bb, Eb, F y G emplean respectivamente -2, -9, -7 y -5 semitonos de escrito a sonido.
- **REQ-04:** Frecuencia y cents permanecen asociados al sonido captado; perfiles en Do mantienen lectura sencilla.
- **REQ-05:** Sin señal, ambas lecturas presentan `--`.
### 3.2 Casos de borde y error
Los nombres no analizables siguen la política segura del servicio existente. La UI no hace aritmética cromática propia ni conserva notas obsoletas durante silencio.

## 4. Diseño Técnico y Arquitectura de la Solución
### 4.1 Capa de Dominio
`InstrumentTranspositionService` y `InstrumentProfileEntity.transpositionSemitones` son la fuente única. No se agrega API paralela.
### 4.2 Capa de Infraestructura / Datos
Sin cambios; la nota de concierto procede de la telemetría acústica.
### 4.3 Capa de Presentación
La barra profesional identifica la nota escrita y añade lectura secundaria rotulada `Real` con la nota de concierto captada. Ambas siguen el refresco reactivo de telemetría.

## 5. Criterios de Rendimiento y Benchmarking
La conversión es escalar y en memoria; no cambia DSP, latencia de audio, buffers ni Isolates.

## 6. Plan de Pruebas y Validación
- [x] Conversión escrito/concierto en Bb (-2), Eb (-9), F (-7) y G (-5).
- [x] Widget: ambas lecturas para los cuatro tonos.
- [x] Regresión para instrumento en Do y ausencia de señal.
- [x] Análisis estático y pruebas focalizadas.

## 7. Referencias Técnicas y Bibliografía
1. `lib/features/instrument/domain/instrument_transposition_service.dart`.
2. `lib/features/instrument/domain/instrument_profile_entity.dart`.
3. Caso de uso UC-271.
