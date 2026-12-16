# Metadatos del Documento
- **ID:** DOC-UX-2026-16
- **Título:** Entrada de archivos desde el explorador de escritorio
- **Estado:** Approved
- **Fecha:** 2026-12-15
- **Fase:** Global
- **Autor:** Tunner

## 1. Resumen Ejecutivo
La ventana recibe archivos musicales del sistema operativo y reutiliza las acciones de apertura del estudio.

## 2. Contexto y fundamento
El arrastre interno usa entidades del estudio; el arrastre externo requiere eventos nativos del sistema. WAV, MP3 y FLAC se clasifican como audio; MusicXML y MIDI como partituras.

## 3. Especificación funcional
Se aceptan archivos reconocidos desde cualquier zona de la ventana. El audio en la consola DJ se carga en el deck A; fuera de ella se usa la apertura habitual. Se rechazan tipos desconocidos, rutas inválidas y lecturas que superen los límites existentes.

## 4. Diseño técnico
El adaptador del plugin entrega archivos al límite de infraestructura. La lectura se limita por categoría antes de crear una entidad del estudio. La presentación delega la apertura al controlador existente. El plugin se habilita en Linux, macOS y Windows.

## 5. Rendimiento
La lectura es asíncrona y limitada por los topes del sistema de archivos. Los archivos se procesan secuencialmente.

## 6. Validación
Pruebas de clasificación, límites, errores y acciones; análisis Flutter y compilaciones de escritorio en CI.

## 7. Referencias
[desktop_drop 0.8.4](https://pub.dev/packages/desktop_drop/versions/0.8.4), compatible con la versión fijada de Flutter. La versión 0.9 requiere un SDK posterior.
