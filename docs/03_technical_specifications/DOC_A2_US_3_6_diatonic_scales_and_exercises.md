# Especificacion Tecnica: Generador Algoritmico de Escalas y Ejercicios con Deletreo Diatonico y Armadura

- **ID del Documento:** DOC-DOMINIO-2026-A2-US-3-6
- **Título Oficial:** Generador Algorítmico de Escalas y Ejercicios con Deletreo Diatónico Estricto y Armadura Dinámica
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-02
- **Fase Asociada:** Fase 3
- **Autor / Revisor Principal:** Tunner Core Team

---

## 1. Resumen Ejecutivo (Executive Summary)

Este documento especifica la arquitectura y el comportamiento del generador procedural de material de estudio y escalas de conservatorio (`AlgorithmicExerciseGenerator`). La solucion reemplaza la proyeccion cromatica heuristica por un modelo basado en teoria musical diatonica estricta utilizando las entidades `Scale` y `Key` del dominio (`package:tunner/core/domain/theory/theory.dart`), garantizando la correccion enarmonica absoluta (por ejemplo, distinguiendo correctamente entre `Do#5` y `Reb5`, o `Mi#5` y `Fa5`) y permitiendo armaduras dinámicas (`key.fifths`) y compases configurables (`TimeSignature`).

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Anteriormente, el generador calculaba notas sumando semitonos sobre una raiz parseada y determinando nombres mediante una heurística basada en MIDI. Esto provocaba errores graves de ortografia musical en tonalidades con alteraciones sostenidas o bemolizadas complejas (como generar `Reb5` en lugar de `Do#5` en Re menor armonica, o `Fa5` en lugar de `E#5` en Fa# mayor), ademas de mantener compases y armaduras rigidamente estaticos.

### 2.2 Fundamento Teorico / Musical
La construccion diatonica se rige por la linea de quintas y la sucesion estricta de nombres de notas naturales `C, D, E, F, G, A, B`, donde cada grado de la escala avanza un paso diatonico y recibe la alteracion algebraica derivada de la tonalidad `Key`.

$$\text{fifths} = \text{naturalFifths}(\text{tonic.step}) + 7 \cdot \text{tonic.alter} + \Delta_5(\text{mode})$$

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Toda escala generada debe utilizar `Scale` y `Key` para asegurar el deletreo diatonico correcto.
- **REQ-02:** El metodo `generate(...)` debe aceptar opcionalmente un parametro `TimeSignature` para configurar compases flexibles.
- **REQ-03:** Las armaduras (`key.fifths`) deben calcularse algebraicamente de forma precisa para cada tonalidad.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `AlgorithmicExerciseGenerator` utiliza `Scale.fromTonic(tonic, mode)` mapeando cada `ExerciseType` a su respectivo `KeyMode` (`major`, `minor`, `harmonicMinor`, `melodicMinor`, etc.).
- Los compases se estructuran dinámicamente con base en el `TimeSignature` provisto.

---

## 5. Criterios de Rendimiento y Benchmarking
- Generacion instantánea en memoria $\le 1\text{ ms}$ sin bloqueos de hilo principal.
- Cero dependencias de UI.
