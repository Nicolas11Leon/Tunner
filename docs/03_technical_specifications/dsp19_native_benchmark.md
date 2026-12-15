# DOC-DSP-2026-869 — Benchmark de audio nativo

- Estado: Approved
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor / Revisor: Mantenedor Tunner

## 1. Resumen ejecutivo
La CI mide el coste de procesamiento de bloques del secuenciador y de las operaciones DSP nativas con cargas reproducibles.

## 2. Contexto y fundamento
### 2.1 Problema
Las pruebas funcionales no cuantifican el presupuesto de CPU del procesamiento nativo.
### 2.2 Fundamento
Un bloque de N frames a frecuencia fs dispone de N/fs segundos. La carga porcentual de un núcleo es 100 × tiempo de CPU del proceso / (bloques × N/fs). Para 128 frames a 48 kHz el presupuesto es 2,667 ms y el 5% equivale a 133,33 µs por bloque.

## 3. Especificación
### 3.1 Requisitos
- Medir el secuenciador con metrónomo y cuatro notas sostenidas y las operaciones de mezcla y ganancia.
- Ejecutar cinco rondas y comparar la mediana de cada carga con el límite de 5%.
- Fallar ante errores de inicialización, reloj o exceso del límite.
### 3.2 Errores
El reloj de CPU no mide la latencia del dispositivo ni la carga de la aplicación completa. La medición informa la carga concreta y debe repetirse en hardware objetivo para evaluar el sistema completo.

## 4. Diseño técnico
### 4.1 Dominio
Se utilizan las funciones existentes del secuenciador.
### 4.2 Infraestructura
Ejecutable C11 independiente, compilado en Linux por CI; reloj de CPU estándar de C.
### 4.3 Presentación
La salida de CI informa microsegundos por bloque y porcentaje de un núcleo.

## 5. Rendimiento
Las rondas tienen un número fijo de bloques. La ejecución es finita y ocurre fuera del hilo de audio.

## 6. Validación
- Compilar con advertencias habilitadas.
- Verificar salida y código de retorno con cargas reales.
- Conservar los resultados de CI.

## 7. Referencias
- Incidencia #665
- Caso de uso 869
- C11, función clock y constante CLOCKS_PER_SEC.
