# UC QA-13: publicar artefactos firmados

**Actor:** Mantenedor de distribución. **Precondiciones:** etiqueta válida, claves y huellas configuradas en GitHub. **Postcondiciones:** artefactos y firmas verificados disponibles para publicación.

## Casos de uso
```mermaid
flowchart LR
  M[Mantenedor] --> P((Publicar distribución))
  P --> F((Firmar artefactos))
  P --> V((Verificar firmas))
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Mantenedor
  participant C as CI
  participant K as Secretos
  participant R as Publicación
  M->>C: Solicitar distribución
  C->>K: Cargar credenciales temporales
  C->>C: Compilar, firmar y verificar
  alt Verificación correcta
    C->>R: Publicar artefactos
  else Credenciales o firma inválidas
    C-->>M: Fallar distribución
  end
```

## Flujo principal
CI compila los artefactos, verifica las firmas y publica los archivos y sus sumas.

## Alternativas y errores
Si falta una clave, no coincide una huella o falla la firma, CI detiene la publicación y limpia las credenciales temporales.
