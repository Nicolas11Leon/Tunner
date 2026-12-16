# VAULT-08: exportación de mezcla

- ID: DOC-VAULT-2026-08
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor del proyecto

## 1. Resumen ejecutivo
La mezcla se renderiza fuera del hilo de interfaz y se exporta en WAV PCM de 24 bits, FLAC o MP3 con progreso visible.

## 2. Contexto y fundamento
La mezcla actual produce WAV de 16 bits. PCM de 24 bits dispone de 2^24 niveles; FLAC conserva las muestras de entrada y MP3 aplica compresión con pérdida.

## 3. Especificación funcional
- REQ-01: renderizar la mezcla fuera del hilo de interfaz.
- REQ-02: ofrecer WAV de 24 bits, FLAC y MP3 con extensión correcta.
- REQ-03: comunicar avance del trabajo y errores de codificación.
### 3.2 Bordes
Una mezcla vacía falla explícitamente. Si el codificador local no está disponible se informa el error y no se guarda un archivo inválido.

## 4. Diseño técnico
### 4.1 Dominio
Enumeración de formatos y contrato opcional de progreso.
### 4.2 Infraestructura
El mezclador existente ejecuta el trabajo en un isolate. El adaptador local usa el ejecutable FFmpeg configurado para FLAC y MP3, con limpieza de temporales.
### 4.3 Presentación
El ViewModel comunica el avance a la vista. La interfaz presenta una barra durante la exportación.

## 5. Rendimiento
El trabajo de mezcla y codificación evita el hilo de interfaz. El progreso de render se calcula por clips procesados; FFmpeg comunica tiempo de salida respecto de duración.

## 6. Validación
- [ ] Verificar formatos, progreso y errores.
- [ ] Ejecutar análisis y regresiones.
- [ ] Revisar CI.

## 7. Referencias
Especificaciones RIFF/WAVE y FLAC; documentación de FFmpeg para `-progress` y codificadores.
