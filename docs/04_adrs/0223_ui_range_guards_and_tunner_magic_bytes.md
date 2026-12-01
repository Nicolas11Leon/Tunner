# ADR 0223: Range Guards and .tunner Magic Bytes Dispatcher

- **Status:** Approved
- **Date:** 2026-12-01
- **Author:** Tunner Core Team
- **Associated Issue:** #324 (A2-US-1.15)

## Context
During robust UI and persistence audits of the Tunner suite, several potential failure vectors and edge cases were identified:
1. `UI-17`: Unsafe index access in `tuner_viewmodel.dart` when `measures` is empty (`_currentMeasureIndex` out of bounds).
2. `UI-18`: Division by zero or negative ranges in `score_editor_modal.dart` (`totalTicks - 1` can be negative or zero).
3. `UI-14`: Potential `NaN` or infinite phase values in `harmonic_beat_gauge.dart`.
4. `UI-16`: Side effects (`AnimationController` start/stop) invoked directly inside `build()` in `practice_recorder_dock.dart`.
5. `UI-19`: Unsynchronized blob strip telemetry ingestion without version/timestamp guards.
6. `UI-10`: False success propagation when saving persisted state in `main_app_shell.dart` and `studio_command_catalog_builder.dart` due to unawaited futures or missing try/catch / mounted checks.
7. `SEC-01`: Unverified file opening for `.tunner` files; files must be dispatched via magic bytes (`PK\x03\x04` for compressed zip container vs `TUNP` for binary codec) with explicit corruption error handling.
8. `SEC-14`: Unbounded DSP benchmark command execution (`dsp bench`), which must be bounded by iteration/frame limits, executed in `Isolate.run`, and properly disposed.
9. `UI-21`: Unconstrained sidebar width in `studio_desktop_app_shell.dart`.

## Decision
1. Implement robust boundary guards (`max(0, ...)`, `isFinite` checks, safe index lookup) across the affected UI viewmodels and widgets.
2. Relocate `AnimationController` lifecycle management from `build()` to `initState()` and `didUpdateWidget()` / `dispose()`.
3. Implement strict magic byte validation (`PK\x03\x04` vs `TUNP`) in the `.tunner` file opening dispatcher, with user-facing notification on corruption or failure.
4. Bound `dsp bench` executions with hard limits on frames/iterations, offloaded to `Isolate.run`, with guaranteed native resource disposal.
5. Ensure proper asynchronous error handling (`try/catch`, `await`, `mounted` checks) for persisted state saving.

## Consequences
- Enhanced stability and robustness against malformed project files or edge-case UI states.
- Prevention of UI jank and lifecycle violations.
- Guaranteed secure and deterministic execution of audio benchmarking.
