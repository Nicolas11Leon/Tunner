# Zoom de formas de onda paralelas
- **ID:** DOC-DJ-2026-683
- **Estado:** Review
- **Fecha de creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Fase 2
- **Autor:** Equipo Tunner

## 1. Resumen
La vista paralela permite ampliar el tiempo alrededor del cabezal de cada deck.

## 2. Fundamento
Para duración D y zoom z, la ventana mide D/z. Su inicio es el cabezal menos media ventana, limitado al intervalo [0, D-D/z]. Cada bin representa un intervalo uniforme de la pista. Los niveles agregados conservan el máximo de cada banda para limitar el dibujo al ancho visible.

## 3. Requisitos
- REQ-01 Zoom continuo entre 1x y 16x compartido por ambos decks.
- REQ-02 Cuadrícula, bucles y cabezales usan la misma transformación temporal.
- REQ-03 Reutilizar bins mientras la fuente no cambie y aislar repintados.
- Una pista sin duración válida utiliza la ventana completa.

## 4. Arquitectura
El análisis nativo y Dart generan 1536 bins para zoom 16x. La presentación prepara niveles de bins y pinta la ventana visible. El dominio y el motor de audio mantienen sus contratos. El control conserva el zoom entre actualizaciones del cabezal. Los registros antiguos de 96 bins se amplían al cargar, conservando la cuadrícula manual.

## 5. Rendimiento
El nivel de detalle limita las columnas aproximadamente a una por dos píxeles lógicos. La caché se reconstruye al cambiar la lista de bins. El análisis genera 1536 bins, 16 veces los 96 originales, para conservar detalle al ampliar. La API nativa mantiene 96 bins para buffers de capacidad anterior. La validación de 60/120 FPS requiere medición en dispositivos representativos.

## 6. Validación
- [x] Probar límites de zoom, ventana y alineación.
- [x] Probar reutilización de caché y controles.
- [ ] Ejecutar análisis y CI.

## 7. Referencias
[ADR-0333](../04_adrs/0333_dj_waveform_zoom.md), [UC-820](../02_use_cases/820_uc_dj18_zoom.md).
