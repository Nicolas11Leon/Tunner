# ADR 0268: Separación Estricta de Infraestructura Fuera del Dominio (ARCH-09)

- **Estado:** Accepted
- **Fecha:** 2026-12-03
- **Fase:** Fase 2 / Fase 3

---

## Contexto
El análisis estático de arquitectura detectó importaciones de `dart:isolate`, `package:crypto` y `package:pdf` dentro de archivos en directorios `domain/`.

## Decisión
Establecer y hacer cumplir la regla arquitectónica `ARCH-09`: la capa `lib/**/domain/` no debe contener referencias a `dart:isolate`, `package:crypto`, `package:pdf` ni mecanismos de E/S o concurrencia de bajo nivel. Toda la infraestructura debe aislarse en `lib/**/data/` o `lib/**/infrastructure/`.

## Consecuencias
- Dominio 100% puro y testeable sin necesidad de entornos de Flutter o workers de Isolate.
- Mayor mantenibilidad y cumplimiento de Clean Architecture.
- Cero regresiones gracias a la suite de pruebas automatizadas de pureza arquitectónica.
