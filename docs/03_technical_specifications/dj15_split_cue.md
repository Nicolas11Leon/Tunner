# Split-Cue de la consola DJ

- ID: DOC-DJ-2026-822
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen ejecutivo

Split-Cue permite comparar el master y las pistas elegidas para preescucha en una salida estéreo.

## 2. Contexto y fundamento

La preescucha toma cada pista después de sus efectos y antes de su fader. La conversión mono de una señal estéreo es M=(L+R)/2. El canal físico izquierdo recibe la suma mono de las pistas seleccionadas y el derecho el master mono. La suma se limita al rango de salida.

## 3. Requisitos

- REQ-01: El fader de una pista no modifica su preescucha.
- REQ-02: Las pistas no seleccionadas no aportan señal a R.
- REQ-03: Desactivar Split-Cue restaura la salida estéreo.
- REQ-04: La captura del master conserva la mezcla estéreo.
- Sin pistas seleccionadas, L permanece en silencio.

## 4. Diseño

El dominio conserva el estado de selección. Un puerto de audio conecta el estado con la matriz del motor nativo. El motor lee una máscara atómica, suma las pistas antes de ganancia y aplica la matriz después del procesamiento master. La presentación utiliza el modelo de vista.

## 5. Rendimiento

La matriz utiliza memoria acotada por bloque y no asigna memoria ni bloquea el callback. La media usa el factor 1/2 para conservar el nivel de dos canales iguales. La salida física no permite master estéreo simultáneo en la misma pareja.

## 6. Validación

- [ ] Verificar señales independientes, fader cero y selección múltiple.
- [ ] Verificar captura, desactivación y ausencia de señal sin selección.
- [ ] Ejecutar análisis, pruebas y CI.

## 7. Referencias

- [Manual de Pioneer DJ, modo Mono Split](https://www.pioneerdj.com/-/media/pioneerdj/downloads/drivers/djm-750/dri1125a.pdf)
