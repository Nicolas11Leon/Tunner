# ADR: puerto de audio para el patchbay

- **Estado:** Propuesto
- **Contexto:** El servicio de dominio del patchbay depende del motor FFI y de la matriz de infraestructura.
- **Decisión:** Inyectar un puerto definido en dominio y proporcionar un adaptador en datos del sintetizador que delega a ambos servicios existentes.
- **Consecuencias:** El dominio queda aislado de esos detalles; la composición que necesite audio debe inyectar el adaptador. No se introduce dependencia ni procesamiento adicional en el callback.
