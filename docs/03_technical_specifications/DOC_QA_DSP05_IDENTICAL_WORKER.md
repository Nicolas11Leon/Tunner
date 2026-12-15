# DOC-QA-2026-02 — Comparación del proceso DSP sin cambios

- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor de Tunner

## 1. Resumen ejecutivo
El benchmark DSP compara cinco ejecuciones alternadas. En #1005 el CPU del proceso varió 47,2% aunque el código DSP no cambió y el procesamiento C quedó dentro del margen.

## 2. Contexto y fundamento
El tiempo de CPU de proceso incluye el runtime y sus hilos. Se calcula por ventana completada; las variaciones del entorno pueden superar el umbral aun con fuentes idénticas.

## 3. Requisitos
REQ-01: Mantener el umbral de CPU cuando cambie el código ejecutado por el benchmark.
REQ-02: Informar CPU como diagnóstico si todas las fuentes pertinentes son idénticas.
REQ-03: Mantener la validación de ventanas y el umbral de procesamiento C.

## 4. Diseño
El comparador comprueba archivos del motor nativo, puente FFI, contrato, FFT, arnés y dependencias. Si falta un archivo o cambia su contenido, conserva el umbral.

## 5. Rendimiento
La comparación lee fuentes una vez al finalizar las mediciones.

## 6. Validación
Pruebas de fuentes iguales, modificaciones y regresiones C; ejecución del flujo de CI.

## 7. Referencias
Benchmark DSP-05 y registro de CI de #1005.
