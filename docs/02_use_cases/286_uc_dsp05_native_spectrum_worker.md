# UC-286: Worker nativo de espectro en tiempo real
- **Clasificación:** DSP-05 | **Estado:** Prototipo de evaluación
- **Actor principal:** Pipeline DSP | **Secundarios:** Worker C11, lector Dart, telemetría

## Objetivo
Medir un worker nativo de FFT sin alterar el análisis de producción: Dart calcula magnitudes del frame vigente; C publica snapshots experimentales no consumidos por el pipeline.

## Precondiciones
- Configuración FFT/hop/tasa válida.
- Backend C disponible o fallback elegido.
- Buffers y worker inicializados.

## Diagrama de casos de uso
```mermaid
flowchart LR
  DSP[Pipeline DSP] -->|ventana| W((Calcular espectro))
  W -->|snapshot coherente| D[Dart]
  D --> T[Telemetría y visualizador]
  W -. sin asset .-> F[Worker Dart fallback]
```

## Flujo principal
1. Pipeline publica PCM en ring.
2. Worker consume ventana y calcula FFT/magnitudes.
3. Publica snapshot versionado.
4. Dart lee snapshot coherente y lo entrega a telemetría.
5. Visualizador consume telemetría coalescida.

## Diagrama de secuencia
```mermaid
sequenceDiagram
  participant P as Pipeline DSP
  participant R as Ring SPSC
  participant W as Worker C11
  participant S as Snapshot
  participant D as Lector Dart
  P->>R: publicar ventana
  W->>R: consumir ventana
  W->>W: FFT y magnitudes
  W->>S: escribir/publicar versión
  D->>S: lectura de intento único
  alt snapshot consistente
    D-->>D: registrar telemetría experimental
  else cambia versión
    D-->>D: registrar no-data
  end
  P->>P: calcular FFT Dart del frame actual
  P-->>D: entregar resultado alineado al frame
```

## Postcondiciones
El análisis de producción corresponde al frame PCM actual; la UI no calcula FFT ni espera. El prototipo C no modifica la salida de audio.

## Verificación
- Contrastar todos los bins con Dart para ventanas compuestas; el sweep cubre N=4096/8192 y bins bajos, medios y cercanos a Nyquist con error absoluto máximo `1e-9`.
- Intercalar 400 publicaciones y lecturas mientras el hilo C procesa; cada snapshot visible debe coincidir íntegramente con una ventana de entrada válida.
- [x] CI #1130 somete el worker a ráfagas periódicas con 16 ventanas por intervalo de 1 ms durante 10 s, alterna geometría 4096/8192 cada 500 ms y valida exactitud/integridad de cada snapshot leído; 10.000 intervalos pasan en shard 2/4.
- Ejecutar la suite focalizada en CI Linux junto a lifecycle, saturación acotada y fallback.
- [x] CI #1127 ejecuta benchmark Dart/C AOT Linux/macOS, 300 ventanas por host sin pérdidas; registra latencia de cómputo/entrega p50/p95/p99, CPU de proceso, memoria nativa fija y delta RSS orientativo. La latencia incluye sondeo de 1 ms y no prueba audio real-time; Windows/Android/iOS necesitan assets y medidas propias.

## Flujos alternativos / error
- Asset ausente: fallback Dart explícito.
- Ring lleno: descartar según política y contar aparte.
- Publicación concurrente: descartar lectura y retornar no-data sin espera.
- Configuración inválida: fallar antes de abrir audio.
- Cierre: detener, unir worker y luego liberar recursos.
