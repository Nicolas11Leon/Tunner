# DOC-VAULT-2026-871 — Conteo previo de grabación

- Estado: Approved
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor / Revisor: Mantenedor Tunner

## 1. Resumen ejecutivo
La Bóveda ofrece un conteo audible de uno o dos compases antes de la toma. El audio guardado comienza en la posición del cabezal.

## 2. Contexto y fundamento
### 2.1 Problema
La grabación inmediata dificulta preparar una entrada musical.
### 2.2 Fundamento
Con BPM referidos a negras, la duración de un compás es 60 × numerador × 4 / (BPM × denominador) segundos. Los pulsos se colocan redondeando su posición absoluta a muestras. La compensación del retorno se aplica antes de retirar el conteo.

## 3. Especificación
- REQ-01: Elegir cero, uno o dos compases y conservar la opción en el proyecto.
- REQ-02: Reproducir clics acentuados según el compás y tempo de la línea de tiempo.
- REQ-03: Excluir el conteo del archivo grabado; cancelar si se detiene durante el conteo.
### 3.2 Errores
Rechazar WAV inválido, ruta de audio cambiada o captura insuficiente. La opción ausente en proyectos antiguos usa un compás.

## 4. Diseño
### 4.1 Dominio
El proyecto guarda el número de compases. Un preparador construye el prefijo de clics sobre el WAV de acompañamiento.
### 4.2 Datos
El servicio de retorno elimina las muestras del prefijo tras compensar la latencia.
### 4.3 Presentación
El control permite seleccionar el conteo y muestra su estado; el cabezal permanece fijo durante la cuenta.

## 5. Rendimiento
El prefijo se prepara fuera del hilo de interfaz. La reproducción y el conteo comparten un único WAV para conservar la alineación de muestras.

## 6. Validación
Verificar duración en compases simples y compuestos, preservación del audio, persistencia, cancelación y recorte de captura. La calibración física requiere una ruta de retorno.

## 7. Referencias
- Incidencia #766
- Caso de uso 871
