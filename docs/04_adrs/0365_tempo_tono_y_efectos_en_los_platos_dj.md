# ADR-0365: Tempo, tono y efectos en las pistas de los platos DJ

- **Estado:** Propuesto
- **Fecha:** 2026-12-28
- **Decisor:** Nicolás León
- **Issue y expediente:** [#1638](https://github.com/Nicolas11Leon/Tunner/issues/1638) · [Expediente 1638](../08_expedientes/EST-E02/1638_tempo_y_efectos_en_los_platos_dj.md)
- **Casos de uso relacionados:** [UC-150](../02_use_cases/150_uc_dj_deck_dsp_chain_stems_filter_and_delay.md), [UC-226](../02_use_cases/226_uc_effects_and_dj_audio_graph.md)
- **Relacionado:** completa el [ADR-0241](0241_audio_graph_effects_and_dj_dsp.md) y el [ADR-0285](0285_wsola_quality_characterization.md)

---

## 1. Contexto

El ADR-0241 decidió que el tempo, el bloqueo de tono, el delay y los Beat FX de la consola DJ se procesan en el motor nativo. En los platos no se cumple:

- El motor crea esos efectos solo para las pistas 0 a 3. Los platos usan la 7 y la 8, y sus órdenes se descartan sin aviso.
- En las pistas que sí los tienen, cambiar el tempo acaba cortando el sonido. En cada bloque se piden 32 o 64 muestras más de las que se usan, y el sobrante llena el búfer.
- Con el bloqueo de tono puesto, el cambio de tonalidad no hace nada. Sin él, cambia también la velocidad de la canción.

### Drivers

| Driver | Por qué pesa en la decisión |
|---|---|
| Mezclar dos canciones de distinto tempo es la función básica de una consola DJ | Hoy no se puede: el mando se mueve y el sonido no cambia |
| El hilo de audio no puede reservar memoria ni esperar | Los efectos tienen que existir antes de sonar |
| La pantalla calcula posición, BPM y sincronización solo con el tempo | Un cambio de tonalidad que altere la velocidad descuadra la mezcla |
| Un equipo modesto mueve dos platos a la vez | El coste por muestra importa más que en un proceso sin conexión |

---

## 2. Decisión

1. **Las pistas de los platos tienen los mismos efectos que las cuatro primeras.** El motor nombra las pistas 7 y 8 con constantes y crea para ellas delay, Beat FX, remuestreador y estirador al arrancar.
2. **Una orden de efectos a una pista que no los tiene devuelve un error.** Ya no se pierde en silencio.
3. **El cambio de tonalidad nunca cambia el tempo**, con el bloqueo puesto o quitado. El bloqueo decide si el tempo arrastra el tono:

   | Bloqueo de tono | Tono que suena | Velocidad de la canción |
   |---|---|---|
   | Puesto | tonalidad elegida | tempo |
   | Quitado | tempo × tonalidad elegida | tempo |

4. **Hay una sola cadena para todos los casos:** estirar con WSOLA y después remuestrear. Con `p = 2^(semitonos/12)`:
   - tono: `p` con bloqueo, `tempo · p` sin él;
   - estiramiento: `tempo / tono`;
   - ritmo del remuestreador: `tono`.
5. **La cadena pide las muestras exactas que necesita.** Cada etapa informa de cuántas le faltan para producir lo que se le pide. No sobra nada, así que nada se acumula ni se tira.
6. **La cadena no interviene hasta que hace falta.** Con tempo 1 y sin cambio de tonalidad, la pista suena idéntica muestra a muestra. Al primer cambio entra sin salto, porque guarda las últimas 16 muestras que sonaron. Desde ahí sigue activa hasta cargar otra canción o saltar dentro de una que está en memoria. Al saltar en una de disco se vacía y sigue activa. Así no aparece un salto cada vez que el tempo pasa por 1.
7. **Todo cambio de posición vacía la cadena.** Después de cargar otra canción, de memoria o de disco, o de saltar, no suena nada de lo anterior. Las demás fuentes del motor no pasan por la cadena.

```mermaid
flowchart LR
    SRC["Canción: memoria o archivo"] --> Q{"¿Tempo 1 y sin<br/>cambio de tonalidad<br/>desde la última carga?"}
    Q -- "sí" --> FX["Ecualizador, filtro,<br/>delay y Beat FX"]
    Q -- "no" --> W["WSOLA<br/>estira tempo / tono"]
    W --> S["Remuestreador<br/>ritmo = tono"]
    S --> FX
    FX --> BUS["Mezcla"]
```

---

## 3. Alternativas y trade-offs

### Dónde viven los efectos

Los efectos de una pista ocupan 2 797 784 bytes: 2,10 MB los Beat FX, 0,52 MB el delay, 0,14 MB el estirador y 0,03 MB el remuestreador.

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Pistas 0 a 3 más las dos de los platos** | Solo 5,6 MB más. Las pruebas y las demás pistas no cambian | El motor conoce qué pistas son platos | Elegida |
| Subir el límite a 9 | Cambio de un número | 14 MB más, y las pistas 4 a 6 no los usan | Descartada |
| Dar efectos a las 16 pistas | Ninguna pista es especial | 33,6 MB más en cada motor abierto | Descartada |
| Solo en los platos | 5,6 MB menos que hoy. Ninguna otra pista usa hoy estos efectos | Las pruebas que ya existen miden en la pista 0, y son la red de seguridad de este cambio | Descartada por ahora; se puede hacer después |
| Crearlos al primer uso | Cero memoria si no se usan | Obliga a reservar memoria en el hilo de audio o a otra sincronización entre hilos | Descartada |
| Llevar los platos a las pistas 0 y 1 | Sin memoria extra | Son las del secuenciador y el metrónomo | Descartada |

### Qué hace el cambio de tonalidad sin bloqueo

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Solo cambia el tono** | La posición, los BPM, los bucles y la sincronización de la pantalla coinciden con lo que suena | Sin bloqueo hay que estirar además de remuestrear | Elegida |
| Cambia tono y velocidad, como un disco más rápido | Una sola etapa | Tres semitonos aceleran la canción un 19 % sin que la pantalla lo refleje. La sincronización se rompe | Descartada |

El reproductor alternativo, que se usa si falta el motor nativo, no puede cambiar el tono por separado. Conserva el comportamiento anterior.

### Cómo se arreglan los cortes

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Pedir las muestras exactas** | No sobra nada. El resultado no depende del tamaño de bloque | Cada etapa tiene que saber cuánto le falta | Elegida |
| Quitar el margen de 32 y 64 muestras | Dos números | El redondeo se acumula igual: a tempo 1,05 sin bloqueo la pista se queda muda a los 108,7 s, y a 0,93 con bloqueo hay cortes desde los 79,5 s | Descartada |
| Agrandar el búfer | Cambio pequeño | Solo retrasa el corte | Descartada |

### Coste del remuestreador

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Mismo filtro, con senos y cosenos por recurrencia** | Mismo resultado y unas seis veces menos cálculo | Código menos directo; una prueba lo compara con la fórmula | Elegida |
| Dejar el filtro como está | Sin cambios | De 7 a 8 % de un núcleo por plato | Descartada |
| Usar el remuestreador por tablas de los clips | Más rápido | De −53 a −97 dB de ruido, frente a −110 a −160 dB del actual | Descartada |

---

## 4. Killers

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| El motor deja de seguir el ritmo del archivo a tempo 2 con bloques grandes | Huecos de silencio con la canción en disco | Medir con el bloque máximo. Si ocurre, agrandar el anillo del archivo, no la cadena |
| El estirado extremo suena mal | Ratio de WSOLA por debajo de 0,5 o por encima de 2, que solo se da al combinar tempo y tonalidad extremos | Se acepta: queda fuera de los mandos de pitch y se documenta |
| Otra pantalla mandaba órdenes que se perdían y ahora recibe un error | Avisos nuevos en el registro | Corregir a quien las manda. No volver a callar el error |
| La cadena añade retraso | La mezcla suena tarde respecto a la pantalla | La cadena lee por adelantado, no retrasa: la primera muestra que sale es la primera que entra. Una prueba lo comprueba |

---

## 5. Consecuencias

### Positivas

- Se pueden mezclar dos canciones de distinto tempo.
- La sincronización, los bucles y la posición de la pantalla coinciden con lo que suena.
- Las pistas que no usan el tempo suenan exactamente igual que antes.

### Negativas

- Cada motor abierto ocupa 5,6 MB más.
- Los graves por debajo de unos 94 Hz se estiran peor: la búsqueda de WSOLA abarca 512 muestras, y ahí no cabe un ciclo entero. Ya era así.
- Un cambio de tonalidad cuesta algo más de cálculo que antes, porque siempre pasa por las dos etapas.

---

## 6. Cómo se verifica

- Una prueba mide frecuencia y velocidad en las pistas 7 y 8 para cada combinación de tempo, bloqueo y tonalidad.
- El resultado es idéntico con bloques de 64, 256, 1024 y 4096 muestras.
- Una canción de cinco minutos suena entera con tempos de 0,5 a 2, con bloqueo y sin él.
- `check_realtime.sh` comprueba que la cadena no reserva memoria ni usa cerrojos en el hilo de audio.
