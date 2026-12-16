# DOC-QA-2026-03 — Cobertura de resiliencia de persistencia

- **Estado:** Draft
- **Creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Global
- **Autor / revisor:** Mantenedor Tunner

## 1. Resumen ejecutivo

Esta tranche añade pruebas deterministas para la restauración de `AppUserSettingsEntity` ante JSON y mapas incompletos o corruptos. Valida que los ajustes válidos se conserven, los campos inválidos vuelvan a valores seguros y las entradas dañadas se descarten con diagnóstico.

## 2. Contexto del problema y fundamento

### 2.1 Planteamiento

Los ajustes persistidos pueden quedar truncados o provenir de versiones anteriores. La restauración defensiva debe evitar excepciones inesperadas y aislar los datos corruptos sin perder campos válidos del mismo documento.

### 2.2 Fundamento

No se introducen algoritmos ni constantes DSP. Los límites numéricos verificados son los contratos ya definidos por `AppUserSettingsEntity`.

## 3. Especificación funcional

- **REQ-01:** Los valores numéricos fuera de rango, no finitos o con tipo incompatible restauran el default de campo y producen una notificación cuando se proporciona callback.
- **REQ-02:** El alias `referencePitchHz` se acepta cuando `referencePitch` no está presente.
- **REQ-03:** Entradas corruptas de listas, mapas y campos opcionales se omiten de manera aislada; entradas válidas permanecen disponibles.
- **REQ-04:** Una raíz JSON que no sea un objeto se rechaza con `FormatException`; JSON sintácticamente inválido conserva el error de decodificación.

### 3.1 Casos de borde

Se prueban claves de mapa no textuales, colecciones con tipos erróneos, valores inválidos en listas y enums desconocidos.

## 4. Diseño técnico

### 4.1 Dominio

Solo se ejercita la entidad existente `AppUserSettingsEntity`; no se cambia su contrato.

### 4.2 Datos

Las pruebas pasan mapas en memoria y JSON literal, sin filesystem ni infraestructura externa.

### 4.3 Presentación

Sin cambios.

## 5. Rendimiento

Las pruebas no alteran el runtime del producto ni sus rutas de audio.

## 6. Validación

Ejecutar el nuevo archivo de pruebas, análisis estático y CI completa. Medir la cobertura combinada del objetivo `lib/core/` y `lib/features/` en el artefacto de CI; mantener #810 abierto hasta alcanzar al menos 90 %.

## 7. Referencias

- Issue [#810](https://github.com/Nicolas11Leon/Tunner/issues/810).
- `lib/features/persistence/domain/app_user_settings_entity.dart`.
