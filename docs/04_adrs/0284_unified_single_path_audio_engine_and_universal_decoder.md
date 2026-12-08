# ADR 0284: Motor de Audio de Ruta Unica y Decodificador Universal

- **Estado:** Aceptado
- **Fecha:** 2026-12-08
- **Fase Asociada:** Fase 4 (Endurecimiento Arquitectonico y Unificacion de Audio)
- **Relacionado:** Documento `DOC-AUDIO-CORE-2026-001`; Caso de Uso `UC-270`; ADR `0001` (Isolate Clock & DSP Pipeline), ADR `0283` (Presupuestos de Rendimiento)
- **Autor:** Tunner Core Audio & Architecture Team

---

## Contexto

Con la consolidación de **Tunner Studio** como un monolito modular con capacidades avanzadas de afinación, reproducción multicanal y análisis espectral, se identificaron fragmentaciones en el enrutamiento de audio:

1. **Multiplicidad de rutas de entrada/salida:** Distintos módulos intentaban inicializar canales de audio de forma independiente, generando conflictos de exclusión de hardware en sistemas operativos de escritorio y móviles.
2. **Duplicación de decodificación:** La carga de muestras PCM y archivos multimedia carecía de un pipeline unificado, provocando bloqueos ocasionales en el hilo principal durante la lectura de archivos pesados.
3. **Desacoplamiento de perfiles acústicos:** La falta de una abstracción formal impedía la aplicación consistente de presets de calibración entre el afinador, el rack modular y los decks de DJ.

---

## Decision

Se adopta formalmente la arquitectura de **Motor de Audio de Ruta Única y Decodificador Universal** bajo las siguientes directrices estructurales:

1. **Instancia Canónica Única (`NativeStudioAudioChannel`):**
   - Todos los flujos de captura y reproducción de audio deben enrutarse exclusivamente a través de la instancia inyectada por `StudioCompositionRoot`.
   - Se prohíbe el acceso directo al hardware de audio desde las capas de presentación o infraestructura dispersas.

2. **Decodificación Universal Asincrona (`Isolate.run`):**
   - La ingestión y decodificación de archivos de audio (WAV, PCM, streams comprimidos) se procesa de manera asincriona fuera del hilo de UI, garantizando fluidez constante a 60/120 FPS.

3. **Perfiles Acústicos Unificados (`AudioProfile`):**
   - Los parámetros de sensibilidad, umbrales de ruido (`Noise Gate`) y rangos de frecuencia se centralizan en la capa de dominio, permitiendo transiciones instantáneas entre perfiles especializados (Vocal, Guitarra, Cuerdas, Viento, Piano).

---

## Consecuencias

### Positivas
- Eliminación absoluta de bloqueos de hardware por múltiples accesos concurrentes al micrófono o tarjeta de sonido.
- Estabilidad garantizada con latencias inferiores a 10 ms en procesamiento DSP.
- Mantenimiento simplificado gracias a la centralización de la lógica de audio en el núcleo de dominio e infraestructura.

### Negativas
- Requiere rigor estricto en la inyección de dependencias (`StudioCompositionRoot`) para evitar acoplamientos rígidos con implementaciones concretas de hardware en pruebas unitarias.
