# ADR 0293: Estado privado para transiciones configurables

- **Estado:** Propuesto
- **Fecha:** 2026-12-11

## Contexto

`TunnerSequencer` permite inicialización preasignada y su disposición forma parte del contrato binario. Ampliarlo puede desbordar memoria de clientes compilados previamente. Las rampas requieren estado persistente por instancia y no deben asignar ni bloquear durante el callback.

## Decisión

Conservar la estructura pública y su API histórica. El motor opaco reserva su estado de transición al crearse y lo entrega a una ruta interna del secuenciador. Los parámetros de transición se modifican por una ruta de comandos segura y sus límites se documentan. Se dividen los archivos por responsabilidades mediante unidades de compilación ordinarias y cabeceras privadas, sin cambiar símbolos públicos existentes.

## Consecuencias

Los consumidores históricos del secuenciador conservan su comportamiento. El suavizado configurable del secuenciador se aplica en la ruta gestionada por el motor; no se promete para consumidores que llamen directamente al procesamiento histórico. Deben verificarse ABI, aislamiento entre instancias, reinicialización y procesamiento en tiempo real. La nueva configuración agrega superficie de API y requiere pruebas y documentación de uso.

## Persistencia e interfaz

La configuración activa es por instancia del motor. La matriz guarda en disco el identificador del perfil y un mapa de duraciones por perfil. El panel avanzado publica un solo comando por edición confirmada. Una cola llena devuelve error al usuario y conserva la preferencia anterior. Si falla el disco, la duración aceptada sigue activa y la interfaz ofrece reintento. La deserialización de matrices antiguas conserva la duración por defecto de 5 ms.
