# ADR-0332 — Caché local versionada
## Estado
Aceptado.
## Contexto
El análisis repetido retrasa la carga y las correcciones manuales deben conservarse.
## Decisión
Guardar metadatos por ruta y firma de archivo en el directorio de soporte. Mantener el almacén de cues existente. Recuperar antes de analizar y escribir mediante reemplazo de archivo.
## Consecuencias
Los cambios de tamaño o fecha invalidan el registro. La firma no detecta cambios que conserven ambos valores. Los archivos de audio permanecen intactos.
