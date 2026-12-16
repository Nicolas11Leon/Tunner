# Caché local de análisis de pistas
- **ID del Documento:** DOC-DJ-2026-680
- **Título Oficial:** Caché de análisis DJ
- **Estado:** Review
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen ejecutivo
La consola recupera el análisis de archivos conocidos para reducir el tiempo de carga.

## 2. Contexto y fundamento
El análisis de tempo recorre el archivo. La clave se estima a partir de ventanas de audio distribuidas. Una firma de tamaño y fecha de modificación identifica cambios ordinarios del archivo.

## 3. Especificación funcional
- REQ-01 guarda BPM, origen, clave disponible, duración y resumen espectral por ruta.
- REQ-02 restaura la cuadrícula editada y los cues mediante el almacén existente.
- REQ-03 invalida registros incompatibles o archivos modificados.
- Un registro corrupto se trata como ausencia de caché. Una clave indeterminada no se guarda como estimación válida.

## 4. Diseño técnico
El dominio define registros y contratos. El almacén local escribe de forma serializada y atómica. El controlador recupera el registro antes de analizar y comprueba la generación de carga. El análisis de muestras se ejecuta fuera del hilo de interfaz.

## 5. Rendimiento
La caché evita recorridos completos en cargas repetidas. El muestreo de clave utiliza tres ventanas de un segundo a 22050 Hz, frecuencia de Nyquist de 11025 Hz supera la frecuencia máxima de las octavas 2–4 del estimador. Cada ventana de 22050 muestras ofrece una resolución nominal de 1 Hz.

## 6. Validación
- [x] Probar lectura, escritura, invalidación y archivos corruptos.
- [x] Probar restauración de cuadrícula y ausencia de análisis en aciertos.
- [ ] Ejecutar análisis, pruebas y CI.

## 7. Referencias
[ADR-0332](../04_adrs/0332_dj_track_cache.md) y [UC-819](../02_use_cases/819_uc_dj12_cache.md).
