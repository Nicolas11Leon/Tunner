# Plan DSP-04: modularización y compatibilidad del secuenciador

- **ID del Plan:** PLAN-GLOBAL-DSP-2026-650-MOD
- **Título de la Implementación:** Modularización del motor y estado privado de rampas
- **Fase del Proyecto:** Global, motor existente
- **Estado:** En progreso
- **ADR Relacionado:** [Estado privado de rampas](../04_adrs/0293_dsp04_estado_privado_rampas.md)
- **Documento Funcional Base:** [Especificación DSP-04](../03_technical_specifications/dsp_04_dezippering.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario
Permitir configurar la duración de la transición de los controles y conservar el contrato binario anterior del secuenciador, manteniendo cada fuente modificada por debajo del límite de 700 líneas.

### 1.2 Límites del alcance
- **Incluido:** partición del motor C11 en unidades de compilación, estado de rampas por instancia, parámetros de configuración, contratos y pruebas.
- **Excluido:** alteración del límite de CI, migración binaria incompatible, dependencias o servicios de red.

## 2. Dependencias y tecnologías

Se utilizan C11, Flutter y las herramientas fijadas en el repositorio. No se añade una biblioteca. Los módulos nativos se compilan en el mismo binario; el callback conserva memoria preasignada y no adquiere bloqueos.

## 3. Plan paso a paso

1. **Dominio:** definir duración válida y valores predeterminados, preservando la fórmula y los contratos actuales.
2. **Infraestructura:** distribuir funciones en unidades C con cabeceras internas; conservar símbolos y layout públicos. Mantener estado de rampa en el motor opaco y proporcionar una ruta de procesamiento interno para él.
3. **Presentación:** conectar la configuración avanzada al estado persistido, con valores y validación explícitos.
4. **Verificación:** comparar tamaño y offsets con la cabecera anterior, ejecutar las pruebas nativas y de callback y las pruebas de configuración, el verificador LOC y CI. Medir el costo de procesamiento cuando se disponga de un benchmark comparable.

## 4. Estrategia de rollback

Punto de restauración: `20106f12d94e722595584237654e2e259e3c08c9`. Revertir la modificación si se detecta una regresión acústica, binaria o de tiempo real.

## 5. Criterios de aceptación

- [ ] Cada archivo fuente modificado tiene hasta 700 líneas; el verificador permanece intacto.
- [ ] La cabecera previa compila y ejecuta sin cambio de tamaño, desplazamientos o símbolos.
- [ ] La duración configurable produce el objetivo, retarget y comportamiento estéreo esperados.
- [ ] No hay asignaciones ni mutex en callback; pruebas, documentación y CI terminan satisfactoriamente.

## 6. Recorrido propuesto para configuración avanzada

1. Una entidad de dominio valida `1 <= duracionMs <= 100` y establece `5` como valor de compatibilidad. `NaN`, infinitos y valores fuera de rango se rechazan. El valor en esta fase es global por motor; control por pista/bus necesitaría un contrato adicional.
2. Un repositorio local serializa y recupera ese valor; datos ausentes o inválidos recuperan `5 ms`. Las escrituras deben estar serializadas y ser atómicas para evitar que selecciones rápidas restauren un valor anterior. La carga tardía no debe sobrescribir una modificación del usuario.
3. El controlador de presentación muestra el valor persistido y solicita guardar/aplicar con manejo explícito de errores. Al recrear el motor, se vuelve a enviar el valor antes de aceptar cambios de mezcla.
4. Un puerto Dart envía `TUNNER_CMD_SET_DEZIPPER_MS` por la cola SPSC existente del motor. Un adaptador usa la biblioteca nativa asociada al motor, incluida la ruta de biblioteca dinámica inyectada en pruebas; no accede a punteros después de `dispose`. El archivo FFI actual supera las 700 líneas y necesita división de biblioteca Dart o adaptador con contrato explícito antes de modificarse.
5. El comando actualiza en el hilo de audio `engine->dezipper_ms` y `engine->sequencer_gain_state.ramp_ms`. Las transiciones posteriores de mute, solo, rutas y clip usan el valor; en ganancias con duración individual prevalece la mayor entre esa duración y el mínimo configurado. Una rampa ya activa termina con el valor con que se inició.
6. La prueba de aceptación debe comprobar: guardar y reabrir preferencias; aplicar al crear/recrear motor; orden de comandos; valores extremos e inválidos; cola llena y motor no disponible; salida PCM a dos duraciones; aislamiento de dos motores; instancia preasignada antigua; y ausencia de asignaciones/bloqueos en callback. La interfaz no debe informar éxito si la persistencia o la cola fallan.

## 7. Evidencia y trabajo pendiente

- El build CMake Linux del prototipo modular enlazó; la sonda de callback reportó `frames=256 forbidden_calls=0`.
- Las pruebas C pasaron con transiciones de 5 y 20 ms y consumidor compilado con la cabecera anterior, con centinela posterior a la estructura; no se ha probado en otras plataformas.
- Dos ejecuciones de un escenario de 8 pistas y bloques de 256 muestras registraron 129–144 µs por bloque con división y 131–178 µs en el código previo, bajo carga variable. Son mediciones exploratorias, no una garantía de rendimiento.
- Una secuencia sintética de 100 bloques, con mute, ganancia y metrónomo, produjo PCM idéntico byte por byte en Linux; la lista de símbolos dinámicos definidos también coincidió. Esto no cubre todas las rutas de audio ni sustituye pruebas de dispositivos.
- La pantalla de presets de la consola maestra usa el puerto de matriz para enviar el cambio por la cola SPSC del motor. Las duraciones se guardan por perfil en el JSON de la matriz. Las escrituras se ordenan y el servicio conserva una edición que ocurra durante la carga inicial.
- El wrapper FFI conserva su biblioteca pública y divide símbolos, tipos ABI, inicialización, comandos y PCM en archivos Dart separados. La ruta de biblioteca compartida inyectada y los native assets usan la misma función de cola.
