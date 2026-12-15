# Distribución de composición en ventanas bajas

- ID: DOC-COMPOSITION-2026-VIEWPORT
- Estado: Review
- Fecha: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
Los controles de composición exceden la altura disponible en determinadas ventanas. La vista debe conservar acceso a todos los controles y al lienzo.

## 2. Contexto
Una columna con elementos de altura intrínseca puede superar la altura del contenedor. El espacio restante debe distribuirse según las restricciones del padre.

## 3. Requisitos
- REQ-01: no desbordar verticalmente con una altura disponible de 325 píxeles.
- REQ-02: permitir desplazamiento de controles y mantener el lienzo accesible.

## 4. Diseño
Solo presentación: medir restricciones mediante LayoutBuilder y limitar las regiones desplazables de controles. Dominio e infraestructura permanecen independientes.

## 5. Rendimiento
Distribución sin ciclos de actualización adicionales ni trabajo de audio.

## 6. Validación
Ejecutar las pruebas de workspace y flujo unificado, y flutter analyze.

## 7. Referencias
Restricciones y distribución de Flutter: https://docs.flutter.dev/ui/layout/constraints
