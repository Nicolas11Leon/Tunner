# Sincronización visual de partitura

- ID: DOC-PEDAGOGY-2026-16
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Tunner

## 1. Resumen
El cursor sigue el transporte de audio nativo cuando está disponible.
## 2. Contexto
Un temporizador independiente deriva respecto al secuenciador. El tick absoluto se convierte a compás y tick local. A BPM b, los ticks por microsegundo son 960 b / 60000000.
## 3. Especificación
Cargar notas en PPQ 960, proyectar instantáneas durante reproducción, mantener pausa y fallback local.
## 4. Arquitectura
El coordinador usa el contrato del secuenciador. La composición inyecta FFI. El pintor consulta la posición en cada frame.
## 5. Rendimiento
Objetivo visual inferior a 10 ms donde el período de audio y la pantalla lo permitan. Interpolación entre instantáneas; sin espera activa.
## 6. QA
Pruebas con transporte simulado, cambios de compás, pausa, reinicio y ausencia de motor.
## 7. Referencias
PPQ y tempo: contrato ISampleAccurateSequencer del proyecto.
