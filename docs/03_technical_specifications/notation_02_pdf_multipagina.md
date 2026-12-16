# Especificación NOTATION-02: OMR PDF multipágina

- **ID:** DOC-OMR-2026-02; **Estado:** Draft
- **Fecha:** 2026-12-11; **Fase:** 4; **Autor:** equipo Tunner

## 1. Resumen ejecutivo
Permitir la selección de páginas y la interpretación explícita de repeticiones en importaciones PDF vectoriales locales.

## 2. Contexto y fundamento
### 2.1 Problema
El código existente procesa cada stream como página, aunque un PDF puede contener varios streams por página o streams ajenos a páginas. El modelo no conserva repeticiones.
### 2.2 Fundamento
ISO 32000-1 define páginas mediante un árbol y `/Contents` como stream o array. MusicXML distingue repetición hacia adelante y hacia atrás en sus barras.

## 3. Especificación funcional
### 3.1 Requisitos
- REQ-01: Ordenar páginas por el árbol y unir los streams de contenido de cada página.
- REQ-02: Rango de páginas 1-based inclusivo validado; omitir rango significa todas.
- REQ-03: Reconocer marcas inequívocas vectoriales y mantener dirección en el compás.
- REQ-04: Opción predeterminada conserva marcas; opción expandir genera dos pasadas acotadas.
### 3.2 Errores y límites
Rechazar referencias o rangos inválidos; advertir páginas sin pentagramas y signos ambiguos. No prometer precisión en fuentes, PDF cifrados, raster, saltos, casillas ni anidamiento no soportado.

El índice y los diccionarios se resuelven localmente con dart_pdf_reader 2.2.0. La batería de pruebas incluye índices clásicos, índices y objetos comprimidos, y actualizaciones incrementales. Cada revisión puede cambiar el formato del índice. Si una revisión clásica reemplaza una página antes comprimida, prevalece su diccionario más reciente incluso al cargar el contenedor anterior. Cada importación comparte un presupuesto de 16 MiB por flujo y 64 MiB en total entre índices, contenedores de objetos, páginas y formularios. La cuota se comprueba antes de guardar cada bloque Deflate. Los flujos directos también consumen presupuesto. Los límites estructurales son 65 536 entradas de índice, 65 536 objetos comprimidos, 65 536 nodos de páginas, 64 niveles de anidamiento y 128 revisiones por archivo. El número de valores directos se limita a 16 veces la cuota de entradas.

## 4. Diseño técnico
### 4.1 Dominio
Opciones y marcas inmutables; expansión explícita y limitada, sin Flutter.
### 4.2 Datos
Resolución local del árbol y streams por página con presupuestos de descompresión existentes; el OMR recibe primitivas de una página por vez. Las invocaciones de Form XObject expanden el contenido con su matriz y recursos heredados. La profundidad máxima de formularios es 32. Cada compás conserva el número de página original al serializar y expandir. Los flujos de dibujo admiten contenido directo y FlateDecode con predictor PNG o TIFF de ocho bits. El reconocimiento óptico depende de que el dibujo contenga geometría vectorial.
### 4.3 Presentación
Controles avanzados en el importador, propagados al servicio; las opciones predeterminadas mantienen compatibilidad.

## 5. Rendimiento
Sin objetivo de latencia de audio para importación de archivos; registrar únicamente métricas medidas. Preservar límites de descompresión para memoria.

## 6. Pruebas y validación
Fixtures deterministas con páginas reordenadas, streams múltiples y no relacionados; rango válido e inválido; barras inicial y final, marcas cercanas y expansión..

## 7. Referencias
- [ISO 32000-1, PDF 1.7](https://opensource.adobe.com/dc-acrobat-sdk-docs/standards/pdfstandards/pdf/PDF32000_2008.pdf).
- [MusicXML 4.0: repeat](https://www.w3.org/2021/06/musicxml40/musicxml-reference/elements/repeat/).
