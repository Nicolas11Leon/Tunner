# VAULT-01: renderizado de la línea de tiempo

- ID: DOC-VAULT-2026-01
- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor del proyecto

## 1. Resumen ejecutivo
Aislar la cuadrícula y las formas de onda permite actualizar las pistas sin repintar sus vecinos. El editor permite ajustar la escala temporal y la altura de las pistas.

## 2. Contexto y fundamento
La cuadrícula y los clips comparten superficies de pintura. Una región de repintado independiente evita invalidar contenido visual estable. La posición horizontal es tiempo en segundos multiplicado por píxeles por segundo; la altura no altera el tiempo.

## 3. Especificación funcional
- REQ-01: aislar cuadrícula y forma de onda mediante RepaintBoundary.
- REQ-02: ajustar altura de pistas dentro de límites legibles y mantener la escala horizontal existente.
- REQ-03: conservar selección, desplazamiento y reproducción.
### 3.2 Bordes
Limitar la altura a valores válidos; no dibujar formas vacías.

## 4. Diseño técnico
### 4.1 Dominio
Sin cambios en las entidades ni unidades temporales.
### 4.2 Infraestructura
Sin cambios en audio o almacenamiento.
### 4.3 Presentación
Separar el fondo del contenido y aislar cada forma de onda. El ViewModel mantiene la altura de pista y notifica cambios de escala.

## 5. Rendimiento
El fondo y las formas se invalidan independientemente. Medir en dispositivos para confirmar objetivos de 60/120 FPS; no se garantiza una tasa por el aislamiento.

## 6. Validación
- [x] Verificar límites de zoom y regiones de pintura.
- [x] Análisis local y pruebas de vista y arquitectura.
- [ ] Revisar los checks de GitHub.

## 7. Referencias
Flutter: RepaintBoundary y CustomPainter.
