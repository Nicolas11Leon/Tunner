# Architecture Decision Record (ADR) 0298: Composición de adaptadores de Terminal OS

- **Estado:** Propuesto
- **Fecha:** 2026-12-13
- **Contexto:** ARCH-10 / #635

## Contexto

`core/terminal` construye adaptadores de audio/DSP y llama directamente a infraestructura de isolates. Esto acopla el núcleo de comandos a mecanismos concretos y oculta quién crea y dispone recursos. El proyecto requiere Clean Architecture y composición en `lib/app/`.

## Decisión

Mantener `core/terminal` como consumidor de contratos de dominio. Declarar en el dominio los puertos mínimos que necesita el kernel, incluyendo el bridge de audio y el runner pesado existente. Crear y cablear implementaciones concretas únicamente desde `lib/app/`. La raíz crea el bridge y transfiere su ciclo de vida al kernel; cada raíz declara si también transfiere ownership del kernel DSL. Los servicios prestados se disponen en su raíz propietaria. Un comando DSP sin cadena inyectada informa una condición no configurada y no fabrica una implementación de infraestructura.

## Consecuencias

- La terminal puede probarse con fakes de dominio sin cargar infraestructura.
- La construcción y disposición pasan a ser visibles en raíces de composición.
- Los callers directos del constructor deben inyectar puertos o usar la composición de aplicación.
- La prueba de arquitectura puede bloquear regresiones con una regla verificable.
- No cambia el comportamiento DSP, los comandos ni las dependencias de plataforma.
