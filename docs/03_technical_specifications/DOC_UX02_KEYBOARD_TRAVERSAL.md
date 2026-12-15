# Metadatos del Documento
- **ID:** DOC-UX-2026-02
- **Título:** Navegación de controles por teclado
- **Estado:** Approved
- **Fecha:** 2026-12-15
- **Fase:** Global
- **Autor:** Tunner

## 1. Resumen Ejecutivo
Los controles continuos reciben foco y se ajustan con flechas. Los espacios ocultos quedan fuera del recorrido.

## 2. Contexto y fundamento
Los controles táctiles personalizados requieren un destino de foco explícito. Flutter ofrece recorrido por orden de lectura y dirección espacial.

## 3. Especificación funcional
Tab y Shift+Tab recorren controles visibles. Las flechas ajustan perillas y faders; Inicio y Fin seleccionan extremos. El foco se indica visualmente.

## 4. Diseño técnico
Un componente de presentación compartido maneja foco y ajustes. Cada espacio conserva su estado y excluye de foco su contenido cuando está oculto.

## 5. Rendimiento
El manejo ocurre por evento de teclado y no interviene en el bucle de audio.

## 6. Validación
Pruebas de widgets comprueban recorrido, controles ocultos, límites y ajuste por flechas.

## 7. Referencias
[Flutter focus](https://docs.flutter.dev/ui/interactivity/focus)
