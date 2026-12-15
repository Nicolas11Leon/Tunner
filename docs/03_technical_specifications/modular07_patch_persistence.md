# MODULAR-07: persistencia de patches

- ID: DOC-MODULAR-2026-07
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor del proyecto

## 1. Resumen ejecutivo
Guardar y restaurar el rack conserva identidades, parámetros y conexiones.

## 2. Contexto y fundamento
El proyecto ya serializa módulos y rutas, pero al cargar cambia identificadores y pierde ajustes de rutas y parámetros.

## 3. Especificación funcional
- REQ-01: conservar identificadores, orden, vista, encendido y parámetros.
- REQ-02: conservar destino, ganancia, silencio y estado de conexiones.
- REQ-03: leer proyectos anteriores sin campos nuevos.
### 3.2 Bordes
Ignorar rutas cuyos puertos no existan. Usar valores predeterminados para campos ausentes.

## 4. Diseño técnico
### 4.1 Dominio
Extender los modelos JSON de módulos, presets y conexiones.
### 4.2 Infraestructura
Reutilizar el repositorio de proyectos existente.
### 4.3 Presentación
Capturar y aplicar los ajustes del afinador vinculado y reconstruir rutas con sus identidades.

## 5. Rendimiento
La serialización se realiza al guardar o cargar, fuera del procesamiento de audio.

## 6. Validación
- [ ] Probar ida y vuelta con identificadores personalizados, parámetros y rutas.
- [ ] Probar compatibilidad anterior y ejecutar análisis y regresiones.
- [ ] Revisar CI.

## 7. Referencias
Modelos TunnerProjectPackage y TunnerToolPreset.
