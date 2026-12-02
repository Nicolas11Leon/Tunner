# ADR 0211: Corpus de Verdad Acustica y Musical como Compuerta de CI (Auditoria v2 - Fase P0)

- **Estado:** Aprobado (parcialmente reemplazado: el punto 4 de la Decision, matriz multiplataforma de CI, queda sustituido por [ADR 0217](0217_ci_linux_only_runners.md); el resto sigue vigente)
- **Fecha:** 2026-11-29
- **Autor:** Nicolas Leon
- **Documento Base:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md) y [PLAN-GLOBAL-AUDIT2-2026-001](../05_implementation_plans/plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Contexto

La Auditoria Forense Integral v2 (`DOC-AUDIT-2026-002`) demostro que, aunque las 1,665 pruebas existentes pasan en verde, validan principalmente contratos estructurales y en varios servicios de `lib/` se consultaba `Platform.environment['FLUTTER_TEST']` (`ARCH-01`) devolviendo rutas simuladas. Adicionalmente, las pruebas de pitch usaban tolerancias anchas en Hz en lugar de cents (`TEST-04`), no existia un corpus sistematico de espectros armonicos ni de 24 acordes sobre `27.5..4186 Hz` a `44.1/48/96 kHz` (`DSP-01`, `DSP-07`), y el unico test de ida y vuelta musical cubria cuatro negras naturales en Do mayor sin validacion XSD offline (`TH-59`).

---

## 2. Decision

1. **Prohibicion Absoluta de Ramas de Test en Produccion (`A2-US-0.1`):**
   - Eliminar toda lectura de `FLUTTER_TEST` dentro de `lib/`. El aislamiento en pruebas se realiza exclusivamente inyectando dobles/fakes a traves de los puertos de dominio.
2. **Corpus Determinista de Verdad Acustica (`A2-US-0.2` - `test/golden_acoustic/`):**
   - Sintetizar deterministamente senoides puras y series armonicas ($1/h$, $1/\sqrt{h}$, fundamental debil y ruido a $-30\text{ dB}$) desde $27.5\text{ Hz}$ ($A_0$) hasta $4186\text{ Hz}$ ($C_8$) a $44.1$, $48$ y $96\text{ kHz}$, exigiendo $|1200 \cdot \log_2(\hat{f}/f_0)| < 1.0\text{ cent}$ ($\le 2\text{ kHz}$) y $< 3.0\text{ cents}$ ($2\text{--}4.2\text{ kHz}$), junto con un corpus de 24 acordes e inspeccion WAV de picos, clicks ($> 8\sigma$), energia inarmonica y DC offset.
3. **Corpus de Ida y Vuelta Musical y Validacion XSD Offline (`A2-US-0.3` - `test/golden_notation/`):**
   - Establecer 30 piezas canonicas (bemoles, dobles alteraciones, ligaduras entre compases, compases compuestos/irregulares `6/8`, `5/4`, `7/8`, tresillos, polifonia a dos voces, instrumentos transpositores, cambios de tempo y percusion GM Canal 10) verificadas en roundtrip `MusicXML <-> Score`, `MIDI <-> Score` y `ABC <-> Score` mas validacion offline contra MusicXML 4.0 XSD en `test/fixtures/`.
   - Los defectos preexistentes descubiertos por ambos corpus se registran inicialmente con `skip: 'Pending <ID>'` trazable al backlog P1-P5 para activar cada caso conforme se corrige su causa raiz.
4. **Compuerta Multiplataforma, Grafo de Arquitectura y E2E AOT MCP (`A2-US-0.4`, `A2-US-0.5`, `A2-US-0.6`):**
   - Ejecutar analisis de grafo real de imports y componentes fuertemente conexas (SCC) sobre `lib/`, proceso real `Process.start` del binario MCP compilado y matriz multiplataforma en GitHub Actions.

---

## 3. Consecuencias

### 3.1 Positivas
- Cualquier regresion matematica en deteccion de pitch, sintesis WAV, ortografia musical o fronteras arquitectonicas falla de forma inmediata y determinista en CI.
- El codigo de produccion ejecuta exactamente las mismas ramas en tests y en tiempo de ejecucion real.

### 3.2 Compromisos y Mitigaciones
- La generacion de senales a 96 kHz y 30 piezas de notacion incrementa ligeramente el tiempo de ejecucion de tests; se mitiga manteniendo duraciones acotadas (ventanas minimas necesarias) y generadores deterministas en memoria sin I/O innecesario.

---

## 4. Verificacion

- `grep -rn "FLUTTER_TEST" lib/` vacio.
- Suites `test/golden_acoustic/`, `test/golden_notation/` y `test/core/architecture/` en verde dentro de `flutter test`.
