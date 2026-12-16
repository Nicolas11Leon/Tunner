# ADR: Colaboradores de presets y sincronización FFI en la matriz de audio (ARCH-05 #630)

- **Estado:** Propuesto
- **Fecha:** 2026-12-11
- **Relacionado:** `DOC-ARCH-05-2026-630`, `PLAN-ARCH-05-AUDIO-MATRIX-2026-630`, ARCH-10 (`ADR-0269`)

## 1. Contexto
`StudioAudioDeviceMatrixService` combina orquestación de matriz, transacciones de preset con rollback y traducción del estado maestro al motor nativo. La fachada excede el umbral de 700 LOC. La ruta de procesamiento por muestra opera en tiempo real y requiere conservar buffers reutilizables, orden de DSP, captura y callbacks actuales.

## 2. Decisión
Extraer la composición de estado de presets/calibración y la sincronización de controles nativos a colaboradores Dart síncronos, deterministas y con dependencias explícitas. Mantener `StudioAudioDeviceMatrixService` como fachada pública responsable de orquestación, persistencia, notificación y rollback. Mantener el callback de audio por muestra sin delegación ni cambios.

## 3. Consecuencias
- **Positivas:** responsabilidades cohesionadas, pruebas unitarias aisladas y cumplimiento del umbral de LOC con contratos públicos preservados.
- **Negativas:** más archivos de infraestructura y una capa explícita de delegación.
- **Riesgos / mitigación:** alterar accidentalmente el orden de sincronización puede cambiar el estado audible; pruebas de interacción verifican valores y orden de llamadas.
