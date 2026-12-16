# UC-810: Recuperar temporales huérfanos de transcodificación

## Objetivo

Eliminar al iniciar Tunner los directorios temporales de transcodificación que quedaron tras una terminación abrupta, sin tocar temporales recientes ni ajenos.

## Actores

- **Principal:** Tunner al iniciar.
- **Secundario:** Sistema de archivos temporal del sistema operativo.

## Precondiciones

- El sistema expone una raíz temporal.
- Tunner usa el prefijo reservado `tunner_transcode_` para los directorios creados por ffmpeg.

## Postcondiciones

- Se eliminaron únicamente directorios Tunner de más de 24 horas.
- Los directorios recientes y las entradas ajenas permanecen intactos.
- Un error individual de limpieza no impide iniciar la aplicación ni limpiar otras entradas.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  App[Tunner al iniciar]
  FS[Sistema de archivos temporal]
  UC((UC-810 Limpiar temporales huérfanos))
  App --> UC
  UC --> FS
```

## Flujo Principal

1. Tunner inicia la operación de limpieza de manera asíncrona.
2. El limpiador enumera las entradas directas de la raíz temporal.
3. Filtra por directorio real y prefijo reservado.
4. Compara la última modificación con el umbral de 24 horas.
5. Elimina recursivamente las entradas vencidas.
6. Tunner continúa el inicio de UI sin esperar la limpieza.

## Diagrama de Secuencia

```mermaid
sequenceDiagram
  participant App as Tunner
  participant Cleaner as Temp cleaner
  participant FS as Sistema de archivos
  App->>Cleaner: iniciar limpieza asíncrona
  Cleaner->>FS: enumerar raíz temporal
  loop cada entrada
    Cleaner->>FS: consultar tipo, nombre y última modificación
    alt directorio propio con edad > 24 h
      Cleaner->>FS: borrar recursivamente
    else reciente o no relacionado
      Cleaner-->>Cleaner: conservar
    end
  end
  Cleaner-->>App: completar sin bloquear runApp
```

## Flujos Alternativos y de Error

- **A1: raíz no disponible.** Se registra el fallo y se devuelve; la aplicación continúa.
- **A2: error al inspeccionar/borrar una entrada.** Se registra esa entrada y se continúa con la siguiente.
- **A3: directorio reciente o nombre ajeno.** Se conserva sin modificar.
- **A4: entrada es archivo o enlace.** Se conserva; el limpiador no sigue enlaces ni borra archivos sueltos.
