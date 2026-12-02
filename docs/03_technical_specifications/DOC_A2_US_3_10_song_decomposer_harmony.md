# Documentación Técnica: Descomposición de Canciones con Ajuste de Octava por Frase y Armonía Diatónica (US 3.10)

- **ID del Documento:** `DOC-SONG-DECOMPOSER-2026-310`
- **Título Oficial:** `Descomposición de Canciones con Octava por Frase y Grados Diatónicos`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Fase Asociada:** `Fase 3`
- **Autor / Revisor Principal:** `Equipo de Ingeniería Tunner / Audio DSP`

---

## 1. Resumen Ejecutivo

Esta especificación detalla la solución arquitectónica y algorítmica para corregir y optimizar el motor de descomposición de canciones (`SongDecomposerService`). Se abordan los defectos de desplazamiento nota a nota que destruían el contorno melódico, la armonización ingenua basada en semitonos fijos en lugar de grados diatónicos modales, la rigidez del radio armónico de séptima menor (`7/4` fijo), la inconsistencia en el parámetro de tempo (`baseBpm`) y la ausencia de `Object.hash` en entidades de datos.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
1. **Desplazamiento de Octava Nota a Nota:** Las heurísticas anteriores aplicaban transformaciones o saltos arbitrarios nota por nota, rompiendo el fraseo y el contorno melódico natural.
2. **Armonización Ingenua:** La generación de tríadas y acordes empleaba intervalos duros sin verificar si la nota armónica pertenecía a los grados diatónicos reales de la tonalidad y modo (`Key`/`Scale`).
3. **Ratio de Séptima Menor Fijo:** Se utilizaba invariablemente el ratio `7/4` para acordes de séptima, ignorando la diferencia acústica y funcional entre la séptima armónica (`7/4`) y la séptima diatónica/funcional (`9/5` o `16/9` según temperamento y modo).
4. **Inconsistencia de `baseBpm` y `hashCode`:** Valores por defecto dispares (68, 75, 120, 126) y uso de operadores XOR obsoletos en lugar de `Object.hash`.

### 2.2 Fundamento Teórico y Musical
- **Agrupación por Frases:** Las frases musicales se segmentan en bloques lógicos (por defecto de 4 compases o por silencios/marcas de fraseo). El desplazamiento de octava se calcula mediante la mediana del registro MIDI de la frase para mantener el centro tonal estable.
- **Grados Diatónicos:** Se mapean los grados de la escala usando `package:tunner/core/domain/theory/theory.dart` para extraer las notas reales del acorde diatónico correspondiente (I, ii, iii, IV, V, vi, vii°).
- **Relación de Frecuencias Justas:** 
$$\text{Ratio 7/4 (Séptima Armónica)} = \frac{7}{4} \approx 968.83 \text{ cents}$$
$$\text{Ratio 9/5 (Séptima Menor Diatónica)} = \frac{9}{5} \approx 1017.96 \text{ cents}$$

---

## 3. Especificación Funcional

- **REQ-01:** Desplazamiento de octava **por frase** utilizando la mediana del rango de la frase preservando los intervalos relativos.
- **REQ-02:** Armonización basada en grados diatónicos reales de la tonalidad/escala (`Key`/`Scale`).
- **REQ-03:** Selección contextual del ratio de séptima menor (`7/4` para armónica/justa, `9/5` o `16/9` para diatónica funcional).
- **REQ-04:** Unificación de `baseBpm` y robustecimiento de métodos `hashCode` mediante `Object.hash`.

---

## 4. Diseño Técnico y Arquitectura

### 4.1 Capa de Dominio (`lib/features/song_library/domain/song_decomposer_service.dart`)
- Incorporación de análisis de frases musicales (`_computePhraseMedians`).
- Selección de tríadas y séptimas diatónicas a través de la teoría musical de `tunner`.
- Uso de `Object.hash` en entidades de datos modificadas.
