# Catálogo de constantes de procesamiento DSP

## Metadatos del documento

- **ID:** DOC-QA-2026-15
- **Estado:** Review
- **Creación:** 2026-12-12
- **Última modificación:** 2026-12-12
- **Fase:** Global
- **Autor / revisor:** Tunner maintainers

## 1. Resumen ejecutivo

Este documento especifica la centralización de parámetros DSP algorítmicos que todavía estaban dispersos en los motores de audio. Cada parámetro tendrá un nombre semántico y una derivación o fundamento acústico, numérico o de compatibilidad. La migración preserva exactamente los valores existentes para mantener el sonido y la precisión actuales.

El catálogo se limita a parámetros de algoritmos DSP: tolerancias numéricas, tiempos, umbrales, bandas y escalas de mezcla. Los valores de protocolo/formato (WAV, MIDI, SF2), datos musicales (notas y afinaciones), valores de inicialización matemática y coeficientes explícitos de ecuaciones no se reinterpretan como opciones DSP.

## 2. Contexto y fundamento

### 2.1 Problema

Una búsqueda numérica encuentra tanto parámetros reales como datos binarios y coeficientes de fórmulas. Reemplazar todo literal dañaría legibilidad y puede alterar formatos. Se requiere una clasificación que haga auditables los parámetros sin cambiar resultados.

### 2.2 Fundamento técnico

- Conversión de milisegundos a muestras: `n = round(t_ms * 10^-3 * f_s)`.
- Constante de suavizado exponencial: `alpha = 1 - exp(-1/(t * f_s))`.
- Piso de estabilización logarítmica: `log(x + epsilon)`; epsilon evita `log(0)` y debe corresponder al dominio numérico de la señal.
- Conversión de amplitud a dBFS: `dBFS = 20 log10(A)`.
- Umbral de Nyquist de filtros: `f < f_s/2`; margen fijo existente se mantiene por compatibilidad.

## 3. Especificación funcional

- **REQ-01:** parámetros de diseño DSP repetidos o no evidentes deben exponerse como constantes con unidades y explicación.
- **REQ-02:** la migración conserva los valores por defecto y la salida de cada motor.
- **REQ-03:** constantes de formato, datos musicales y coeficientes algebraicos permanecen junto a su contexto.
- **REQ-04:** el inventario señala los parámetros de motores aún no migrados para que se completen en entregas siguientes sin exceder el límite por PR.

### Casos de borde

Los valores límite no cambian. Entradas NaN/infinitas continúan usando las mismas protecciones; el cero continúa siendo un valor válido de silencio cuando corresponda.

## 4. Diseño técnico

### 4.1 Dominio

Un catálogo Dart puro en `lib/core/audio/domain/audio_dsp_constants.dart` organiza constantes por algoritmo: limitador, remuestreador, filtro biquad, dinámica, reverb, ADSR, TD-PSOLA, espacialización binaural, convolución IR y oscilador SF2. No agrega dependencias ni estado mutable.

### 4.2 Infraestructura

Los motores existentes importan el catálogo en sus capas de dominio. No cambia captura, FFI, formatos de archivo, hilos ni transporte de audio.

### 4.3 Presentación

Sin cambios de presentación. La futura personalización de parámetros de usuario requiere entidades/configuración explícita y queda fuera de esta centralización.

## 5. Parámetros y derivaciones

Se documentan en el código junto a cada grupo para que los usuarios de cada motor encuentren la unidad y razón sin navegar otra capa. Como ejemplos, el umbral `1e-12` protege divisiones de energía cercanas a cero; el límite de 2.8 ms del lifter vocal acota la envolvente espectral a una escala temporal corta; `0.65` ciclos de período para la búsqueda PSOLA limita el desplazamiento dentro de la marca periódica detectada; el suavizado de bypass de 5 ms evita discontinuidades audibles.

### 5.1 Inventario de auditoría

| Dominio / motor | Estado | Clasificación |
|---|---|---|
| Afinador (`TunerDspConstants`) | Ya centralizado antes de QA-15 | Ventanas, saltos, claridad y unidades de captura documentados en `tuner_dsp_constants.dart`. |
| Remuestreo sinc | Migrado | Semiancho de kernel y tolerancias de sinc/normalización. |
| Limitador offline | Migrado | Techo, look-ahead, ataque, release y piso de pico. |
| EQ Biquad y dinámica maestra | Migrados | Defaults, guardas de frecuencia/Q, normalización y tiempos del detector. |
| Reverb Schroeder y ADSR | Migrados | Escalas de delays, bypass, realimentación y tiempos/nivel de envolvente. |
| TD-PSOLA vocal, panner binaural, convolución IR y oscilador SF2 | Migrados | Rangos, umbrales, tiempos, heurísticas acústicas, protección numérica y normalización de salida documentados por motor. |
| Renderizador de stems y renderizador de partituras WAV | Pendiente de descomposición | Cada archivo excede 1.100 LOC y el límite de proyecto prohíbe cambiarlos hasta separarlos en módulos menores. Seguidos en [#884](https://github.com/Nicolas11Leon/Tunner/issues/884) y [#885](https://github.com/Nicolas11Leon/Tunner/issues/885). |
| MIDI, WAV y SF2 | Excluidos intencionalmente | Los valores que codifican la especificación se mantienen junto a codecs y parsers, con nombre de campo/protocolo. |

QA-15 migra diez motores que cumplen el límite de tamaño. Los dos renderizadores monolíticos requieren primero extracción mecánica sin cambio de comportamiento; sus parámetros quedarán bajo historias derivadas para conservar el límite LOC y probar cada módulo de forma independiente.

## 6. QA

- [x] Pruebas de regresión DSP existentes sin cambios de salida (4 shards CI en verde).
- [x] Pruebas focalizadas de constantes y valores límite.
- [x] `flutter analyze` limpio.
- [x] Auditoría de longitud máxima de 700 líneas en cada archivo fuente modificado.

## 7. Referencias

1. Smith, J. O., *Introduction to Digital Filters*, Stanford CCRMA.
2. Zölzer, U. (ed.), *DAFX: Digital Audio Effects*.
3. AGENTS.md, sección 5.3: documentación de constantes DSP.
