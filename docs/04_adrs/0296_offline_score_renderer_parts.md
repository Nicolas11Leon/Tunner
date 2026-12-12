# ADR-0296: modularización interna del renderer WAV de partituras

- **Estado:** Propuesto
- **Contexto:** `OfflineScoreWavRenderer` supera 700 LOC y combina extracción temporal, síntesis, render por sesiones, mezclas estéreo y codificación. Su API es consumida por síntesis y exportación.
- **Decisión:** dividir operaciones en partes Dart de la misma biblioteca y mantener `OfflineScoreWavRenderer` como fachada. Conservar motor inyectado, firmas públicas, cálculos y delegación del codec. Nombrar y documentar unidades de los parámetros existentes sin cambiar sus valores.
- **Consecuencias:** las responsabilidades se pueden leer y auditar por separado, los símbolos privados permanecen accesibles dentro de la biblioteca y no se agrega costo de red ni dependencia. El refactor requiere regresión de audio para impedir alteraciones por movimiento de código.
