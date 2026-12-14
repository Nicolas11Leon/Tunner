# DOC-DSP-03: Panner binaural analítico en el render nativo

## Metadatos del Documento

- **ID del Documento:** `DOC-DSP-03-2026-001`
- **Título Oficial:** Integración en C11 del panner binaural analítico ITD/ILD
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo

Esta especificación integra al render nativo C11 la aproximación analítica ITD/ILD que el proyecto ya ofrece en `BinauralPannerEngine` Dart. El propósito es que la configuración de panorama para práctica con auriculares afecte audio real del motor nativo, mediante un comando FFI aplicado en el hilo de render.

El procesamiento es un panorama binaural ligero basado en un modelo esférico simplificado. No usa HRIR medidas, datos SOFA ni representa una HRTF individualizada; la UI debe conservar la etiqueta “panorama binaural simple”.

## 2. Contexto y Fundamento Físico

La implementación actual calcula ITD y una aproximación de ILD en Dart, pero el motor expuesto por `NativeAudioEngineFfi` no tiene esta etapa. El panner C11 opera sobre una fuente mono por pista, mantiene buffers circulares y estado IIR de tamaño fijo y procesa dentro de la cadena por pista.

Para $|\theta|\le\pi/2$, el retraso contralateral es:

$$\Delta t=\frac{r}{c}(|\theta|+\sin|\theta|)$$

Para $\pi/2<|\theta|\le\pi$, se refleja el ángulo hacia el plano posterior: $\theta'=\pi-|\theta|$, y $\Delta t=(r/c)(\theta'+\sin\theta')$. Se usan $r=0.0875$ m como radio craneal medio y $c=343$ m/s como velocidad del sonido de referencia. El máximo ocurre a $90^\circ$: aproximadamente $0.656$ ms, equivalente a 28.9 muestras a 44.1 kHz y 31.5 muestras a 48 kHz.

La aproximación ILD usa un filtro paso bajo IIR de un polo en el oído contralateral, con corte dependiente del ángulo lateral efectivo $\theta_e=\min(|\theta|,\pi-|\theta|)$. Este ángulo es cero al frente y atrás y máximo ($\pi/2$) en los laterales:

$$f_c=f_{max}-(f_{max}-f_{min})\frac{2\theta_e}{\pi}$$

$$\alpha=e^{-2\pi f_c/f_s},\qquad y[n]=(1-\alpha)x[n]+\alpha y[n-1]$$

Se fijan $f_{min}=1500$ Hz y $f_{max}=18000$ Hz para mantener $f_c$ por debajo de Nyquist a 44.1 kHz. El corte alcanza el mínimo en azimut lateral, donde la sombra acústica debe ser máxima; recupera el corte máximo en el eje frontal y posterior para no sumar coloración en esos planos. La interpolación de retardo es lineal y su memoria circular tendrá como mínimo 64 muestras: más del doble del retardo físico máximo previsto en las tasas soportadas.

## 3. Requerimientos Funcionales

- **REQ-01:** Cada pista tiene panner deshabilitado por defecto y estado de memoria fijo inicializado fuera del callback.
- **REQ-02:** Un comando FFI fija enable/bypass y azimut en grados; el render aplica el cambio con una rampa acotada.
- **REQ-03:** Con panner deshabilitado, la ruta mantiene su salida estéreo previa.
- **REQ-04:** Con panner habilitado, la señal mono se distribuye a L/R con ITD e ILD según las fórmulas anteriores; no se colapsa a mono el estado bypass.
- **REQ-05:** El callback no realiza alloc/free, I/O, mutex ni espera.
- **REQ-06:** Muestras no finitas se reemplazan por silencio antes de actualizar el estado; azimut se limita al rango $[-180^\circ,180^\circ]$ y la salida no contiene NaN/Inf.

## 4. Diseño Técnico

### 4.1 Dominio

`BinauralPannerEntity` y `BinauralPannerEngine` siguen siendo contratos/modelo analítico Dart. No dependen del C nativo ni de Flutter. Los parámetros físicos compartidos y sus derivaciones se mantienen documentados aquí y en el ADR.

### 4.2 Infraestructura

El motor guarda por pista: enable, parámetros objetivo y suavizados, dos líneas de retardo circulares de 64 muestras, índices de escritura y estados de filtro. Un nuevo tipo de comando de la cola lock-free transporta azimut y bypass. La cola conserva su tamaño y ABI POD actual; el wrapper `NativeAudioEngineFfi` documenta el valor numérico sincronizado con el enum C.

El procesador se inserta tras el EQ/filtro de pista y antes de la suma al bus para que el enrutamiento y medidores sigan reflejando el audio procesado. Los cambios de comandos solo mutan estado persistente del engine; el callback no reserva memoria.

### 4.3 Presentación

Esta etapa entrega el comando FFI para que la capa de aplicación controle la pista. La activación desde el preset Headphone Binaural Practice y el control visible de azimut se implementan en DSP-03B (#913). No se anuncia HRTF ni se agrega personalización anatómica.

## 5. Rendimiento y Memoria

Cada pista usa 128 floats para las dos líneas de 64 muestras ($512$ bytes), más escalares de estado. El almacenamiento es independiente del tamaño del bloque y no crece durante render. La rampa predeterminada dura 5 ms para evitar zipper noise y se limita a 1000 ms para acotar el contador de muestras; el caller puede usar 0 ms si necesita cambio inmediato.

## 6. Plan de Validación

- Pruebas nativas con impulsos a $0^\circ$, $\pm90^\circ$ y $180^\circ$ a 44.1/48 kHz.
- Verificar que el pico aparece en el oído ipsilateral primero y que el retardo medido coincide con la fórmula dentro de una muestra.
- Verificar filtro ILD contralateral, bypass exacto, límites y comandos FFI.
- Prueba de rampa al cambiar de azimut sin discontinuidad mayor al límite definido por el cambio de ganancia del modelo.
- Guard realtime para render durante fuente activa.
- CI Linux/Android, `flutter analyze` y regresiones del motor.

## 7. Limitaciones

Este algoritmo aproxima las pistas horizontales ITD e ILD de una cabeza esférica. No modela pabellones, elevación perceptual, individualización, movimiento de cabeza ni HRIR medidas. La localización tridimensional precisa requiere otra decisión y una fuente de datos acústicos compatible.
