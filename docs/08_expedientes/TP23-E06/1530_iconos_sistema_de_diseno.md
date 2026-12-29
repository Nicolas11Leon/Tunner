# Expediente 1530: recuperar las dos comprobaciones de iconos del sistema de diseño

## Metadatos del Expediente

- **Issue:** [#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530)
- **Épica, fase y carril:** [TP23-E06 (#1506)](https://github.com/Nicolas11Leon/Tunner/issues/1506) · EST Fase 0 · Carril plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1635](https://github.com/Nicolas11Leon/Tunner/pull/1635)
- **ADR y casos de uso relacionados:** [ADR 0276](../../04_adrs/0276_design_tokens_and_studio_icon_migration.md) (obliga a usar `StudioIcon`), [ADR 0166](../../04_adrs/0166_pro_oled_monochrome_theme_workbench_and_icon_registry.md) y [ADR 0167](../../04_adrs/0167_asset_manifest_icon_cache_and_painter_clipping.md) (catálogo y resolución de iconos), [UC 175](../../02_use_cases/175_uc_studio_icon_manifest_and_painters_hardening.md). No hay ADR nuevo: se amplía el catálogo que ya decidió el ADR 0166, que recibe una enmienda.

---

## 1. Plan

- **Qué problema tiene el usuario:** dos comprobaciones de iconos fallan en `qa` desde el 20 de diciembre de 2026 y tapan los fallos nuevos de su grupo. Además, cada módulo pinta los iconos de cerrar, error, aviso y reintentar por su cuenta, así que no cambian cuando cambie la iconografía del estudio.
- **Qué cambiará:** el catálogo del estudio tendrá iconos propios para cerrar, error, aviso y reintentar. Los siete usos directos que entraron ese día pasan a `StudioIcon`. Quien usa la app verá los mismos dibujos, salvo la lupa del buscador de SoundFont, que será la del estudio.
- **Qué no se va a tocar:** los umbrales y las exclusiones de las pruebas; los demás usos directos de `Icons.*`; los colores, los textos y los otros iconos del selector de SoundFont, que son del [#1347](https://github.com/Nicolas11Leon/Tunner/issues/1347); los iconos mal elegidos del resto de la app, que son del [#1272](https://github.com/Nicolas11Leon/Tunner/issues/1272).
- **Hecho cuando:**
  - las dos comprobaciones de `us_9_tokens_migration_test.dart` pasan con el mismo límite (menos de 150) y la misma lista de exclusiones;
  - el selector de SoundFont tiene cero usos directos;
  - cada control migrado conserva su nombre accesible, se alcanza con el tabulador, se activa con el teclado y tiene un contraste de 3 a 1 o más, en tema oscuro y en tema claro;
  - un lector de pantalla no encuentra ninguna imagen sin nombre nueva.

## 2. Análisis

### Estado actual y causa

`qa` en `bc5003dd` tiene 156 usos directos fuera del sistema de diseño, con un máximo de 149, y dos en el selector de SoundFont, donde no se admite ninguno. Los siete de más entraron en cuatro PR del mismo día:

| PR | Archivo | Icono | Recuento |
|---|---|---|---|
| [#1487](https://github.com/Nicolas11Leon/Tunner/pull/1487) | `instrument_soundfont_selector_modal.dart:487,492` | `search`, `close` | 149 a 151 |
| [#1491](https://github.com/Nicolas11Leon/Tunner/pull/1491) | `practice_recording_player_modal.dart:317,341` | `error_outline_rounded`, `close_rounded` | 151 a 153 |
| [#1496](https://github.com/Nicolas11Leon/Tunner/pull/1496) | `omr_review_dialog.dart:184` | `warning_amber_rounded` | 153 a 154 |
| [#1495](https://github.com/Nicolas11Leon/Tunner/pull/1495) | `practice_recorder_dock.dart:108,144` | `error_outline_rounded`, `refresh_rounded` | 154 a 156 |

La causa común es que el catálogo no tiene esos iconos. De sus 44 identificadores, ninguno significa error, aviso ni reintentar. Para cerrar solo existe `uiCloseConfirm`, que dibuja una marca de verificación y un aspa juntas, y casi transparentes.

### Medición del contraste

Color `textMuted` sobre el fondo del campo de texto, a 18 píxeles, con la imagen que elige `StudioIcon` para cada densidad de pantalla. La referencia para iconos es 3 a 1 (WCAG 2.2, criterio 1.4.11). Se da el contraste del trazo más marcado y la parte del cuadro que ocupa el dibujo.

| Icono | OLED | Oscuro | Obsidiana | Claro | Ocupa |
|---|---|---|---|---|---|
| Aspa actual (`Icons.close`) | 3,73 | 4,40 | 3,81 | 5,10 | 11,6 % |
| `uiCloseConfirm`, densidad 1 | 1,16 | 1,27 | 1,20 | 1,27 | 1,8 % |
| `uiCloseConfirm`, densidad 2 | 1,63 | 1,91 | 1,72 | 1,88 | 2,7 % |
| Lupa actual (`Icons.search`) | 3,73 | 4,40 | 3,81 | 5,10 | 14,5 % |
| `uiSearch`, densidad 1 | 3,68 | 4,35 | 3,77 | 5,01 | 21,3 % |
| `uiSearch`, densidad 2 | 3,73 | 4,40 | 3,81 | 5,10 | 24,6 % |

`uiSearch` sirve. `uiCloseConfirm` no: el botón de limpiar la búsqueda dejaría de verse.

### Dos efectos de cambiar `Icon` por `StudioIcon`

1. **Imagen sin nombre.** `StudioIcon` dibuja el PNG con `Image.asset`, que por defecto se anuncia como imagen. No recibe ninguna etiqueta, así que el lector de pantalla encuentra una imagen sin nombre junto al campo de búsqueda. `Icon` sin etiqueta no se anuncia. Está en `lib/core/design_system/atoms/studio_icon.dart:268,276`.
2. **Tamaño.** El campo de texto impone un mínimo de 48 x 48 píxeles a su icono. `Icon` se centra y sigue midiendo 18; el PNG de `StudioIcon` se estira hasta 48.

- **Piezas ya escritas que se pueden aprovechar:** el catálogo ya admite iconos sin PNG. Hay seis, y `StudioIcon` les dibuja el glifo que indica `fallbackIconFor`. Cuando exista su PNG o su SVG, cambian en toda la app a la vez.
- **Drivers:** `qa` en verde para poder protegerla (EST-005). El ADR 0276 pide que los módulos no nombren glifos.
- **Killers:**
  - *Cumplir el recuento y empeorar la pantalla.* Señal: contraste por debajo de 3 a 1 o controles sin nombre. Respuesta: la prueba nueva mide las dos cosas en los dos temas.
  - *Chocar con el #1272*, que también ampliará el catálogo. Respuesta: se usa su mismo nombre, `uiRefresh`, y no se toca ningún uso de `uiCloseConfirm`.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Añadir `uiClose`, `uiError`, `uiWarning` y `uiRefresh` sin PNG | Mismo dibujo que hoy, un solo sitio que cambiar y el catálogo deja de tener el hueco que causó el fallo | El catálogo pasa de 44 a 48 identificadores | Elegida |
| Usar `uiCloseConfirm` para cerrar y `uiPower` para reintentar | No amplía el catálogo | Botón de limpiar casi invisible y un icono de apagado para reintentar | Descartada |
| Migrar otros siete iconos que ya tienen equivalente | Un solo identificador nuevo | Toca módulos ajenos y deja la causa: el próximo aviso de error volvería a usar `Icons.*` | Descartada |
| Usar `fallbackOverride: Icons.close` | No amplía el catálogo | Sigue siendo un uso directo y cuenta igual | Descartada |
| Subir el límite o excluir archivos | Verde inmediato | Anula la comprobación; el issue lo prohíbe | Descartada |

## 3. Diagramas

```mermaid
flowchart TD
    A[Un módulo necesita un icono] --> B{Está en StudioIconId}
    B -- "no, antes de este cambio" --> C[Usa Icons.* directamente]
    C --> D[Sube el recuento y falla la comprobación]
    B -- sí --> E[StudioIcon]
    E --> F{Hay SVG o PNG propio}
    F -- sí --> G[Dibuja la imagen, sin anunciarla como imagen suelta]
    F -- no --> H[Dibuja el glifo de fallbackIconFor]
    I[uiClose, uiError, uiWarning, uiRefresh] --> B
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `lib/core/design_system/domain/studio_icon_catalog.dart`: cuatro identificadores nuevos, `uiClose`, `uiRefresh`, `uiError` y `uiWarning`. Pasa de 44 a 48. Ninguno tiene PNG todavía.
  - `lib/core/design_system/atoms/studio_icon.dart`: el glifo de cada uno de los cuatro, y las imágenes dejan de anunciarse a los lectores de pantalla.
  - Los siete usos directos pasan a `StudioIcon` en `instrument_soundfont_selector_modal.dart` (2), `practice_recording_player_modal.dart` (2), `omr_review_dialog.dart` (1) y `practice_recorder_dock.dart` (2).
  - `us_9_tokens_migration_test.dart`: el reproductor y el diálogo de revisión OMR ya no tienen usos directos, así que entran en la lista de archivos que deben seguir en cero. Los límites y las exclusiones no cambian.
- **Qué fue distinto al plan, y por qué:**
  - La lupa del buscador va dentro de un `Center`. Sin él, el campo de texto la estira de 18 a 48 píxeles.
  - El aspa del reproductor tenía las puntas redondeadas y ahora las tiene rectas, como la del selector. Las dos usan el mismo icono.
- **Constantes nuevas y su justificación:** 3 a 1 es el contraste mínimo de un icono según WCAG 2.2, criterio 1.4.11. La prueba lo mide en el 2 % de píxeles más marcados del icono: su borde suavizado siempre contrasta menos y daría un fallo falso.
- **Cómo volver atrás si falla:** revertir el commit `765c7dbf`. No cambia datos guardados ni ajustes.

## 5. Pruebas

| Recuento de `Icons.*` | Antes (`bc5003dd`) | Después | Límite |
|---|---|---|---|
| Fuera del sistema de diseño | 156 | 149 | Menos de 150 |
| Selector de SoundFont | 2 | 0 | 0 |
| Reproductor de prácticas | 2 | 0 | 0, nuevo |
| Diálogo de revisión OMR | 1 | 0 | 0, nuevo |
| Panel de grabación | 4 | 2 | Sin límite propio |

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| Las dos comprobaciones de iconos | Fallan: 156 y 2 | Pasan: 149 y 0 | `test/core/design_system/us_9_tokens_migration_test.dart` |
| Grupo de diseño completo | Fallan las dos anteriores | 106 pasan | `test/core/design_system/` |
| `StudioIcon` no añade imágenes sin nombre | Falla | Pasa | `test/core/design_system/studio_icon_and_oled_theme_test.dart` |
| Buscador de SoundFont: contraste, tamaño, nombre y teclado, en oscuro y claro | No existía | Pasa | `test/features/audio_synthesizer/ux_065_soundfont_modal_overflow_test.dart` |
| Aviso de error del panel de grabación: contraste y reintentar con el teclado, en oscuro y claro | No existía | Pasa | `test/features/practice_recorder/ux_037_recorder_error_and_native_test.dart` |
| Error del reproductor: contraste, nombre y cerrar con el teclado, en oscuro y claro | No existía | Pasa | `test/features/practice_recorder/ux_039_reactive_recording_player_test.dart` |
| Aviso de la revisión OMR: contraste y texto que lo nombra, en oscuro y claro | No existía | Pasa | `test/features/universal_importer/ux_137_omr_review_dialog_test.dart` |

Se comprobó que las pruebas detectan cada error, provocándolo a propósito:

| Error provocado | Resultado |
|---|---|
| Las imágenes vuelven a anunciarse sin nombre | Fallan 3 |
| `uiCloseConfirm` en el botón de limpiar | Fallan 2: contraste de 1,14 y 1,25 |
| `uiCloseConfirm` en el reproductor | Fallan 2 |
| Lupa sin centrar | Fallan 2: mide 48 en vez de 18 |
| Botón de limpiar sin nombre | Fallan 2 |

Puerta de calidad completa en local, sin tarjeta de sonido:

| Comprobación | Resultado |
|---|---|
| Análisis, formato, tamaño de archivos y guiones de CI | Sin avisos |
| Cobertura | 88,99 % (mínimo 70 %) |
| Grupo 0, el de diseño | 903 pasan, 1 falla: una de tiempo |
| Grupo 1 | 871 pasan, 1 falla: una de tiempo |
| Grupo 2 | 918 pasan, 2 fallan: dos de tiempo |
| Grupo 3 | 2254 pasan, 1 falla: la del registrador ([#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531)), que ya falla en `qa` |

Las cuatro de tiempo fallaron con los cuatro grupos a la vez en un solo ordenador: `us_5_3_media_vault_playback_and_persistence_test.dart`, `a2_us_1_7_heavy_compute_isolate_offload_test.dart`, `us_fs_02_fast_polyphonic_song_transcription_test.dart` y `chord_truth_corpus_test.dart`. Solas pasan dos de dos veces y no usan el código que cambia.

En la CI del [PR #1635](https://github.com/Nicolas11Leon/Tunner/pull/1635), el grupo de diseño, `Test Shard (0/4)`, pasa: [892 pruebas, 0 fallos](https://github.com/Nicolas11Leon/Tunner/actions/runs/52182069589/job/161363025572).

Con los arreglos de los PR [#1634](https://github.com/Nicolas11Leon/Tunner/pull/1634), [#1635](https://github.com/Nicolas11Leon/Tunner/pull/1635), [#1636](https://github.com/Nicolas11Leon/Tunner/pull/1636) y [#1637](https://github.com/Nicolas11Leon/Tunner/pull/1637) juntos, la puerta completa pasa en local: los cuatro grupos suman 4957 pruebas sin fallos, la cobertura es del 89,00 % y pasan los cuatro archivos de integración.

- **Comprobado en la app:** no. El contraste se midió sobre los controles reales, pintados por la prueba con la fuente de iconos de la app.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:** un lector de pantalla real. Las pruebas leen el árbol de accesibilidad que Flutter le entrega.

### Lo que queda fuera

- El recuento está en 149 y el límite admite 149. El próximo uso directo de `Icons.*` volverá a hacer fallar la comprobación, que es su función. Con los cuatro iconos nuevos, los avisos y los errores ya tienen alternativa.
- El botón de descartar el aviso del panel de grabación sigue usando `uiCloseConfirm`, casi invisible a ese tamaño. Es del [#1272](https://github.com/Nicolas11Leon/Tunner/issues/1272).
- Los textos y los colores del selector son del [#1347](https://github.com/Nicolas11Leon/Tunner/issues/1347). Este cambio solo toca dos iconos de su buscador.

## 6. Arreglos

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| Sin fallos hasta ahora | | | | |

## 7. Cierre

- [x] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [x] Los textos nuevos están en español e inglés. No aplica: no hay textos de interfaz nuevos.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados.
