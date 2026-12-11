# ADR 0292: Estabilidad tonal configurable

- **Estado:** Propuesto
- **Contexto:** El MPM ya interpola submuestra. El suavizado reduce variaciones, pero añade retraso y no garantiza ±0,2 cents con ruido. El usuario necesita elegir el compromiso y conservarlo sin red.
- **Decisión:** Persistir una constante temporal en el perfil acústico existente y transmitirla en la configuración del worker. El valor predeterminado cero preserva la respuesta anterior. Suavizar solo mediciones confirmadas de MPM en log-frecuencia; reiniciar ante pérdida de tono, cambio de configuración o salto superior a 10 cents. No usar el prototipo de fase sin validación de lock.
- **Consecuencias:** No se añaden dependencias, comunicación de red ni asignaciones proporcionales al tamaño de ventana. Los perfiles estables responden más lentamente; el filtrado no elimina sesgo, vibrato ni ruido arbitrario y la constante es configurable. Los datos persistidos antiguos recuperan 0 ms.
