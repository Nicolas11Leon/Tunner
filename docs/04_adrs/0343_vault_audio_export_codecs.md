# ADR 0343: Codificación local de exportaciones de audio

## Estado
Aceptado para revisión.

## Contexto
La bóveda ya utiliza FFmpeg local para decodificación. FLAC y MP3 requieren codificadores específicos y disponibilidad en el equipo.

## Decisión
Renderizar PCM de 24 bits en el isolate existente y usar FFmpeg local para codificar FLAC y MP3. Comunicar errores cuando falte el ejecutable o el codificador.

## Consecuencias
WAV funciona sin FFmpeg. Los formatos comprimidos requieren FFmpeg con los codificadores correspondientes. Se limpian los archivos temporales al finalizar.

La coordinación de exportación del ViewModel se mantiene en una extensión privada de su biblioteca para limitar el tamaño del archivo principal.
