# Intercambio MusicXML comprimido

- **ID:** DOC-NOTATION-2026-01
- **Estado:** Review
- **Fecha de creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Fase 3
- **Autor:** Tunner

## 1. Resumen
El intercambio MXL permite transportar una partitura MusicXML con sus partes en un archivo local.
## 2. Contexto
Un ZIP contiene el documento principal y un manifiesto. Las partes conservan sus nombres y datos de notación. La duración musical se expresa en divisiones por negra.
## 3. Especificación
REQ-01: resolver la primera raíz MusicXML declarada. REQ-02: exportar mimetype y META-INF/container.xml. Rechazar rutas inseguras y cuotas excedidas.
## 4. Diseño
El dominio conserva las partes; la infraestructura procesa ZIP y XML. El editor ofrece exportación del paquete activo.
## 5. Rendimiento
Procesamiento local al importar y exportar, con límites de descompresión.
## 6. Validación
Pruebas de varias partes, compases, claves, articulaciones, manifiestos y archivos inválidos.
## 7. Referencias
[MusicXML 4.0: archivos comprimidos](https://www.w3.org/2021/06/musicxml40/tutorial/compressed-mxl-files/)
