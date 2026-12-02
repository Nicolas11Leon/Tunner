# Documentación Técnica: A2-US-3.7 - Reconocedor de Acordes con Vocabulario Ampliado, Bajo e Inversiones

- **ID del Documento:** `DOC-DOMINIO-2026-A2-US-3-7`
- **Título Oficial:** Reconocedor Polifónico de Acordes con Vocabulario Ampliado, Enarmonía de Bajo e Inversiones
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-02
- **Fase Asociada:** Fase 3 (Análisis Armónico Avanzado y Teoría Musical)
- **Autor / Revisor Principal:** Equipo de Arquitectura de Audio y Dominio Tunner

---

## 1. Resumen Ejecutivo (Executive Summary)

La historia de usuario **A2-US-3.7** amplía el motor de reconocimiento polifónico de acordes (`PolyphonicChordRecognizer` y `ChromaVectorCalculator`) para dar soporte a un vocabulario armónico completo de nivel profesional (incluyendo tétradas complejas, extensiones superiores, acordes suspendidos y de potencia), detección acústica precisa de la nota de bajo más grave (fundamental o nota de inversión en formato `/bajo`), y resolución enarmónica contextual estricta (eliminando notaciones incorrectas como `D#` en favor de `Eb` cuando corresponda).

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Las versiones previas del reconocedor de acordes se limitaban a tríadas básicas, séptimas dominantes, mayores, menores, disminuidas, aumentadas y suspendidas (`sus2`/`sus4`), careciendo de:
1. Tétradas y extensiones avanzadas (`m7b5`, `dim7`, `mMaj7`, `6`, `9`, `11`, `13`, `add9`, `7sus4`, `5`).
2. Detección y representación formal de inversiones (`C/E`, `Cmaj7/G`, etc.).
3. Resolución enarmónica estricta por intervalos y tonalidad (evitando `D#` cuando acústicamente y teóricamente corresponde a `Eb`).
4. Precisión superior al 95% en un corpus de prueba exhaustivo de acordes sintéticos y reales.

### 2.2 Fundamento Teórico / Acústico
El sistema calcula el vector de cromagrama de 12 clases (Pitch Class Profile) mediante una transformada FFT Radix-2 con ventana de Hann y corrección parabólica de fase. El reconocimiento de calidad armónica se realiza por máxima similitud de coseno sobre plantillas normalizadas $L_2$, ponderando la nota de bajo detectada mediante un sesgo de desempate enarmónico y estructural:

$$\text{score} = \cos(\mathbf{c}, \mathbf{t}) + \delta(\text{bass}, \text{root})$$

---

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos (REQ)
- **REQ-01:** Soporte completo de vocabulario armónico: `major`, `minor`, `diminished`, `augmented`, `dominant7`, `major7`, `minor7`, `diminished7`, `halfDiminished7` (`m7b5`), `dim7`, `mMaj7`, `6`, `9`, `11`, `13`, `add9`, `7sus4`, `sus4`, `sus2`, `powerChord` (`5`).
- **REQ-02:** Detección de la nota de bajo real más grave y representación en notación estándar (`/bajo`).
- **REQ-03:** Enarmonía contextual por intervalos (regla de alteración por alteraciones sostenidas vs bemolizadas).
- **REQ-04:** Precisión superior al 95% en el corpus de prueba verificado.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (`lib/features/chord_analyzer/domain/`)
- Ampliación de `ChordQuality` y `ChordEntity` para soportar inversiones (`bassNoteIndex`, sufijos slash) y nuevas especies armónicas.
- Actualización de plantillas en `PolyphonicChordRecognizer`.

### 4.2 Capa de Infraestructura / DSP (`lib/features/chord_analyzer/domain/chroma_vector_calculator.dart`)
- Detección mejorada de la frecuencia fundamental en el registro grave (`minMidiNote` a `maxMidiNote`) para extraer correctamente el pitch class del bajo.
