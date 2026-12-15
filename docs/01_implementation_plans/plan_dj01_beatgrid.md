# Plan DJ-01
- **ID del Plan:** PLAN-F2-DJ-2026-669
- **Título de la Implementación:** Edición manual del beatgrid
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0329](../04_adrs/0329_dj_beatgrid.md)
- **Documento Funcional Base:** [DJ-01](../03_technical_specifications/dj01_beatgrid.md)

## 1. Alcance y objetivos
Permitir corregir el tempo y el primer tiempo de cada deck mediante pulsaciones, desplazamiento y mitad o doble de BPM. Mostrar la cuadrícula alineada con la pista. La persistencia y los mapas de tempo variable quedan para trabajos posteriores.

## 2. Dependencias
Dart y Flutter existentes. No se incorporan dependencias nativas ni trabajo al callback de audio.

## 3. Ejecución
1. [x] Definir modelo y cálculos puros con pruebas.
2. [x] Integrar el estado de cada deck y reiniciarlo al cargar una pista.
3. [x] Añadir editor y representar la cuadrícula en la forma de onda.
4. [ ] Ejecutar análisis, pruebas y controles de CI.

## 4. Rollback
Revertir la PR sobre cb6ab472. La edición solo modifica estado de sesión y no altera archivos de audio.

## 5. Aceptación
- [x] BPM y desplazamiento editables por deck con validación.
- [x] Tap tempo, mitad y doble conservan el origen elegido.
- [x] Cuadrícula y fase reflejan la edición.
- [ ] Pruebas, análisis y CI aprobados.
