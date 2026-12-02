# ADR 0216: Arquitectura de Estudio Guitarra (GarageBand) y Modulo MCP por Instrumento

## Estado
Aprobado (Approved) - 2026-12-01

## Contexto
Tunner contaba con un diapason basico de notas individuales (`FretboardTactileWidget`) y un modulo MCP general de catalogo (`InstrumentsMcpModule`), pero carecia de un estudio de guitarra orientado a acordes, rasgueo y arpegios estilo *My Guitar / GarageBand*, asi como de un patron de micro-modulo MCP dedicado por instrumento.

## Decisión
1. **Motor de Dominio Puro (`lib/features/instrument/domain/guitar_studio_engine.dart`):**
   - Modelar afinaciones de 6 cuerdas (`Standard`, `Drop D`, `DADGAD`, `Open G`), cejilla (`Capo 0..7`), diccionario de digitaciones reales (`C`, `Cm`, `D`, `Dm`, `E`, `Em`, `F`, `G`, `A`, `Am`, `B7`, `G7`, `C7`, `D7`), calculo exacto de notas MIDI/Hz por cuerda, sintesis PCM de rasgueo progresivo (18 ms entre cuerdas) y conversion a `List<MeasureEntity>`.
2. **UI Tactil Estilo GarageBand (`lib/features/instrument/presentation/guitar_garageband_studio_widget.dart`):**
   - Proveer tiras verticales de acordes (*Chord Strips*) interactivas con soporte de toque y arrastre vertical para rasgueo, selector de afinacion, capo y conmutador de vista entre tiras de acordes y diapason.
3. **Modulo MCP Dedicado (`lib/mcp/modules/guitar_mcp_module.dart`):**
   - Registrar el modulo `guitar` en `tunner_mcp_bootstrap.dart` exponiendo el recurso `tunner://guitar/chords` y las herramientas `guitar.get_chord_voicing`, `guitar.strum_to_score` y `guitar.synthesize_chord_wav`, sirviendo como plantilla canonica para futuros modulos MCP por instrumento.

## Consecuencias
### Positivas
- Patron modular replicable para crear micro-MCPs dedicados por instrumento (Piano, Bateria, Bajo, Vientos) sin sobrecargar `InstrumentsMcpModule`.
- Experiencia musical practica inmediata para compositores y guitarristas.
### Negativas / Mitigaciones
- Aumenta ligeramente el numero de herramientas en el registro MCP global; se mantiene agrupado bajo el prefijo `guitar.*`.
