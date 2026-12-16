# VAULT-02: corte y fundidos por clip

- ID: DOC-VAULT-2026-829
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
La línea de tiempo permite dividir clips sin alterar sus fuentes y aplicar fundidos por clip.

## 2. Contexto y fundamento
El corte conserva la posición de la fuente. Para una fase normalizada x entre 0 y 1, el fundido lineal usa x y el exponencial usa (exp(5x)−1)/(exp(5)−1). El exponente adimensional 5 determina la curvatura; ambos extremos son 0 y 1. La salida invierte la fase. Si se solapan, se multiplican las ganancias.

## 3. Requisitos
REQ-01: cortar solo dentro del clip y mantener el intervalo de fuente. REQ-02: guardar duración y curva de cada fundido. REQ-03: conservar la fase de la envolvente al cortar. REQ-04: proyectos antiguos sin fundidos mantienen ganancia unitaria. Los cortes inválidos no modifican el proyecto.

## 4. Diseño
Dominio: envolvente inmutable y operaciones de proyecto. Datos: aplicar ganancia por muestra en el mixdown. Presentación: menú por clip y controles de duración y curva; invalidar caché al editar.

## 5. Rendimiento
Evaluación por muestra solo cuando existe un fundido; no se asignan buffers adicionales. El mixdown se ejecuta fuera del hilo de UI.

## 6. Validación
Pruebas de límites, continuidad tras corte, JSON, caché y mezcla. Ejecutar análisis y regresiones de la bóveda.

## 7. Referencias
[Entidad de línea de tiempo](../../lib/features/media_vault/domain/timeline_project_entity.dart).
