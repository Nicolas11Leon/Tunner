# MODULAR-11: procesamiento vocal en segundo plano

- ID: DOC-MODULAR-2026-11
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor del proyecto

## 1. Resumen ejecutivo
La resíntesis vocal se ejecuta en un isolate persistente para liberar el hilo de interfaz.

## 2. Contexto y fundamento
TD-PSOLA procesa muestras y marcas de período. La frecuencia y la velocidad de retune determinan la relación de corrección mediante el cuantizador existente.

## 3. Especificación funcional
- REQ-01: procesar bloques vocales fuera del hilo principal.
- REQ-02: conservar el estado del cuantizador y aplicar cambios de escala y retune.
- REQ-03: limitar la cola y liberar recursos al retirar módulos.
### 3.2 Bordes
Descartar bloques pendientes obsoletos bajo sobrecarga. Un fallo del worker deja el audio sin resultado procesado y permite reiniciarlo.

## 4. Diseño técnico
### 4.1 Dominio
Worker de cálculo con mensajes Dart y un procesador TD-PSOLA por instancia.
### 4.2 Infraestructura
Sin acceso a dispositivos o red. El isolate espera mensajes sin sondeo.
### 4.3 Presentación
El rack envía bloques y publica el último resultado válido si el módulo sigue activo.

## 5. Rendimiento
Una solicitud en curso y una pendiente por módulo limitan memoria y retraso. Medir tiempos en dispositivos para confirmar el objetivo de latencia.

## 6. Validación
- [ ] Probar orden, cambios de configuración y cierre.
- [ ] Ejecutar análisis y regresiones.
- [ ] Revisar CI.

## 7. Referencias
Implementación existente de TdPsolaPitchShifter y ScaleQuantizer.
