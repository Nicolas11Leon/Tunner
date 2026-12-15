# DOC-VAULT03-2026-01 — Rejilla de la línea de tiempo

- Estado: Review
- Fecha: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor de Tunner

## 1. Resumen
Permitir colocar clips por compás, negra o posición libre en la Bóveda.

## 2. Fundamento
Con BPM referido a negras, la duración de una negra es 60000/BPM ms.
Un compás N/D dura (60000/BPM) × N × 4/D ms. El origen es el inicio del proyecto.

## 3. Requisitos
El modo elegido se aplica al colocar y mover clips y al resolver colisiones.
La configuración se conserva al guardar. Los proyectos anteriores conservan
su comportamiento de rejilla activada o desactivada.

## 4. Diseño
El proyecto de dominio calcula los límites. La presentación permite elegir
modo y métrica y dibuja los límites de compás correspondientes.

## 5. Rendimiento
La cuantización utiliza aritmética constante por posición.

## 6. Validación
Probar límites, colisiones, cambios de BPM, métrica y serialización anterior.

## 7. Referencias
VAULT-03, timeline_project_entity.dart.
