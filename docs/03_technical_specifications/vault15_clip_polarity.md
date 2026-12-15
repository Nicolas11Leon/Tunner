# DOC-VAULT-2026-15 — Ganancia y polaridad de clips

- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor: Equipo Tunner

## 1. Resumen ejecutivo
Cada clip permite ajustar ganancia e invertir polaridad sin modificar el audio original.

## 2. Contexto y fundamento
En grabaciones con varios micrófonos la suma puede cancelar componentes comunes. Invertir polaridad multiplica cada muestra por −1; equivale a 180° para una sinusoidal. La ganancia lineal g corresponde a 20 log10(g) dB para g > 0. El desplazamiento temporal se controla mediante la posición del clip.

## 3. Especificación
- REQ-01: Ajustar ganancia lineal entre 0 y 1,5.
- REQ-02: Invertir polaridad por clip en la mezcla y persistir el ajuste.
- REQ-03: Los proyectos antiguos conservan polaridad normal.

## 4. Diseño
La entidad guarda los parámetros; el mezclador aplica signo y ganancia a las muestras. El editor actualiza el proyecto e invalida la mezcla en caché. La fuente permanece intacta.

## 5. Rendimiento
Una multiplicación por signo al calcular la ganancia de cada clip. No se añaden buffers.

## 6. Validación
Comprobar serialización, límites, división de clips y cancelación de señales opuestas en la mezcla.

## 7. Referencias
Definición de ganancia de amplitud en decibelios y superposición lineal.
