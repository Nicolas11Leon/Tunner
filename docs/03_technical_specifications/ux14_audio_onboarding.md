# DOC-UX-2026-868 — Configuración inicial de audio

- Estado: Approved
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor / Revisor: Mantenedor Tunner

## 1. Resumen ejecutivo
El asistente guía la selección de entrada, salida y perfil en tres pasos. La finalización local evita repetir la guía en cada inicio.

## 2. Contexto y justificación
### 2.1 Problema
La configuración de audio está repartida entre controles del estudio. El usuario nuevo necesita una ruta guiada.
### 2.2 Fundamento
Se reutilizan las operaciones de la matriz de audio y los perfiles existentes. No se generan señales ni se modifican algoritmos DSP.

## 3. Especificación funcional
### 3.1 Requisitos
- REQ-01: Mostrar la guía al iniciar cuando no exista una finalización guardada.
- REQ-02: Permitir elegir entrada, salida y perfil desde las opciones disponibles.
- REQ-03: Guardar la finalización o la omisión localmente y permitir reabrir la guía desde preferencias.
### 3.2 Errores
Un fallo de configuración conserva el paso para reintentar. Un fallo al guardar se comunica y permite reintentar. No se exige permiso de micrófono para navegar.

## 4. Diseño técnico
### 4.1 Dominio
Contrato de estado de finalización independiente del almacenamiento.
### 4.2 Datos
Adaptador local con escritura atómica; en pruebas se utiliza memoria.
### 4.3 Presentación
Diálogo de tres pasos que utiliza la matriz existente y se abre después del primer frame.

## 5. Rendimiento
Una lectura al inicio y una escritura al terminar; sin trabajo en el bucle de audio.

## 6. Validación
Pruebas del estado inicial, navegación, selección, omisión, reapertura y errores de persistencia. Análisis y regresión mediante CI.

## 7. Referencias
- Incidencia #808
- Caso de uso 868
