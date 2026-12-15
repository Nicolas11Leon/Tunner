# DOC-VAULT12-2026-01 — Grabación con compensación por retorno

- ID: DOC-VAULT12-2026-01
- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor de Tunner

## 1. Resumen ejecutivo
La Bóveda permite grabar una pista junto al acompañamiento. Una calibración física previa mide el retorno de la ruta de audio y permite recortar el retardo de captura antes de colocar la toma.

## 2. Contexto y fundamento
La entrada y la salida añaden colas y conversiones que dependen del dispositivo. Se reproduce una señal conocida y se busca su retorno por correlación normalizada. Si el máximo válido está en la muestra k respecto al inicio de reproducción, el retardo es k / Fs segundos. La compensación elimina del PCM las muestras previas al inicio y coloca el clip en la posición del acompañamiento.

El barrido dura 0,16 s, con frecuencia instantánea f(t) = 600 + 1800 t/0,16 Hz. La fase es 2π(600t + 1800t²/(2 × 0,16)); una ventana Hann reduce discontinuidades. La amplitud de 8191/32768 equivale aproximadamente a −12 dBFS antes de la ganancia del canal.

Para cada retardo k, se calcula |Σ x[i] y[i+k]| / √(Σ x[i]² Σ y[i+k]²). La búsqueda evalúa cada muestra de retardo y una de cada cuatro muestras de señal. A 32 kHz la tasa de evaluación es 8 kHz y su Nyquist de 4 kHz supera los 2,4 kHz del barrido. El máximo admisible es 0,75 s; se exige correlación ≥ 0,65 y una diferencia de 0,08 frente a máximos separados más de 20 ms. Son límites conservadores de aceptación, pendientes de caracterización física.

## 3. Especificación funcional
REQ-01: Solicitar conexión física de salida a entrada y medir antes de grabar.
REQ-02: Guardar la medición por entrada, salida, frecuencia y tamaño de búfer.
REQ-03: Rechazar silencio, correlación ambigua, cambios de ruta y capturas incompatibles.
REQ-04: Grabar junto al acompañamiento y guardar la toma alineada como pista independiente.
REQ-05: Liberar captura y reproducción al cancelar o cerrar; conservar una calibración válida anterior si falla una nueva.

## 4. Diseño
El dominio define ruta, perfil y resultado. Infraestructura coordina captura y canal de reproducción y ejecuta la correlación fuera del hilo de interfaz. La presentación ofrece calibración y grabación mediante el contrato de dominio. Las rutas sin identificadores estables requieren seleccionar dispositivos explícitos.

## 5. Rendimiento
La búsqueda tiene un intervalo acotado y usa muestras diezmadas para localizar el máximo antes del ajuste fino. La captura se limita a cinco minutos; el margen de tres segundos cubre preparación y retorno. El canal se prepara en silencio antes de iniciar la captura para evitar que el tamaño del acompañamiento altere el instante de inicio. La precisión depende de la estabilidad del reloj y de la ruta física; la medición de retorno no separa entrada y salida.

## 6. Validación
- Pruebas de retardo conocido, ruido, silencio y rutas distintas.
- Pruebas de recorte y posición de clips, errores y liberación de recursos.
- Validación física con retorno conectado en cada plataforma soportada.

## 7. Referencias
VAULT-12; ADR 0361; caso de uso 862.
