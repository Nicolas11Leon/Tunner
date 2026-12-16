# Especificación técnica QA-22: síntesis offline modular de stems

## Metadatos del documento

- **ID del documento:** DOC-AUDIO-2026-22
- **Título oficial:** Modularización compatible del sintetizador offline de stems
- **Estado:** Review
- **Fecha de creación:** 2026-12-12
- **Última modificación:** 2026-12-12
- **Fase asociada:** Global
- **Autor / revisor principal:** Tunner maintainers

## 1. Resumen ejecutivo

`StemAudioSynthesizer` concentra síntesis de voz instrumental, clic, pads, pistas, codificación WAV, importación de tomas y exportación MIDI en un archivo de más de 1.100 líneas. Eso impide corregir los parámetros tímbricos con seguridad bajo el límite de 700 LOC y dificulta aislar regresiones.

QA-22 divide las operaciones en mixins de dominio dentro de archivos Dart `part`, manteniendo una sola biblioteca y la fachada pública `StemAudioSynthesizer`. La extracción no modifica algoritmos ni el orden de operaciones. Un catálogo documenta las envolventes y niveles fallback, con pruebas PCM de referencia previas y posteriores.

## 2. Contexto y fundamento

### 2.1 Planteamiento

El motor usa rutas diferentes cuando hay SoundFont/pool polifónico y cuando se sintetiza localmente. La ruta fallback combina armónicos y envolventes por muestra; sus perfiles se describen con amplitud normalizada y se escalan a la representación PCM interna.

### 2.2 Fundamento tímbrico y temporal

- Muestras por etapa: `N = round(f_s * t_s)`.
- Envolvente de ataque lineal: `a[n] = n/N_attack`.
- Envolvente de liberación lineal: `a[n] = A_sustain * (1 - n/N_release)`.
- Fallback de melodía: `x(t) = 0.75 sin(2πft) + 0.18 sin(4πft) + 0.07 sin(6πft)`.
- Fallback de acompañamiento: `x(t) = 0.50 sin(2πf_root t) + 0.30 sin(2πf_third t) + 0.20 sin(2πf_fifth t)`.
- La mezcla de canales aplica los factores estéreo existentes por pista; el master WAV conserva su codificador y limitador actuales.

## 3. Especificación funcional

- **REQ-01:** la fachada conserva constructor `const`, estática `midiPitchToFrequency`, constantes públicas y firmas públicas de métodos.
- **REQ-02:** los métodos se organizan en archivos de dominio menores de 700 líneas sin cambios de algoritmo ni semántica.
- **REQ-03:** toda envolvente, ganancia armónica, escala interna y factor fijo de paneo fallback tiene nombre, unidad y fundamento en `StemFallbackDspConstants`.
- **REQ-04:** para entradas iguales, las rutas fallback devuelven las mismas longitudes, muestras de referencia y pico que antes de la extracción.
- **REQ-05:** los codecs, escalas de PCM por formato, bytes RIFF y constantes MIDI permanecen junto a sus contratos.

### 3.2 Casos de borde y error

Partitura vacía, duración cero, nota de silencio, BPM fuera de rango, referencia A4 no finita, toma nula/PCM sin cabecera y duración mayor que el buffer deben conservar exactamente las respuestas actuales.

## 4. Diseño técnico y arquitectura

### 4.1 Dominio

La clase `StemAudioSynthesizer` permanece como fachada stateless. Mixins en partes de la misma biblioteca contienen operaciones de temporización, síntesis fallback, codec WAV y exportación. Las partes comparten tipos privados de Dart; la clase continúa con constructor const y mantiene los mismos métodos de instancia.

El catálogo `AudioDspConstants` incorpora una agrupación para los perfiles fallback. No se extrae lógica de mezcla o de codec a infraestructura ni se agrega dependencia.

### 4.2 Infraestructura / datos

Las dependencias existentes —SoundFont, `PolyphonicVoicePool`, WAV, MIDI y tomas grabadas— mantienen sus contratos y orden de invocación. No se modifica FFI, hilos ni transporte.

### 4.3 Presentación

Sin cambios de UI. Los consumidores siguen inyectando o construyendo `const StemAudioSynthesizer()`.

## 5. Parámetros fallback

| Perfil | Parámetro | Valor actual | Unidad / interpretación |
|---|---|---:|---|
| Melodía | ataque | 15 | ms, además limitado al 15% de nota |
| Melodía | release | 25 | ms, además limitado al 20% de nota |
| Melodía | amplitud sostenida | 0.85 | lineal normalizada |
| Melodía | parciales | 0.75 / 0.18 / 0.07 | fundamental, 2.º y 3.º parcial |
| Melodía | escala interna | 24000 | amplitud de PCM interno |
| Acompañamiento | ataque / release | 50 / 80 | ms |
| Acompañamiento | amplitud | 0.60 | lineal normalizada |
| Acompañamiento | acordes | 0.50 / 0.30 / 0.20 | raíz, tercera, quinta |
| Acompañamiento | escala interna | 16000 | amplitud de PCM interno |
| Pista individual | ataque / release | 15 / 30 | ms |
| Pista individual | amplitud | 0.85 | lineal normalizada |
| Pista individual | 2.º parcial | 0.35 | relación con fundamental |
| Pista individual | escala interna | 22000 | amplitud de PCM interno |
| Mezcla master | pan fallback | 0.80 / 0.75 / 0.65 | ganancia por canal según posición de pista |

Los tiempos se convierten a muestras con `round(t_ms * 0.001 * f_s)`. La escala 32768 del WAV/PCM16 es una conversión de formato y no se mueve a esta tabla.

## 6. QA y rendimiento

- [ ] Ejecutar pruebas de síntesis fallback y exportación de stems existentes.
- [ ] Añadir regresión PCM exacta de muestras seleccionadas, longitud y pico.
- [ ] `flutter analyze --no-pub` y cuatro shards CI verdes.
- [ ] Cada archivo de fuente nuevo/modificado queda bajo 700 LOC.
- [ ] El refactor no agrega buffers ni asignaciones al bucle por muestra.

## 7. Referencias

1. AGENTS.md, reglas de arquitectura, LOC y documentación DSP.
2. `CanonicalWavCodec` y `CanonicalMidiExporter`: contratos de formatos existentes.
3. `StemAudioSynthesizer` previo a QA-22: implementación de referencia para la regresión PCM.
