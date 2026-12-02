# ADR 0233: Desplazamiento de Octava por Frase y Armonía Diatónica en Descomposición de Canciones

- **Estado:** `Approved`
- **Fecha:** `2026-12-02`
- **Fase:** `Fase 3`

## Contexto
El servicio de descomposición de canciones (`SongDecomposerService`) presentaba limitaciones acústicas y musicales: desplazamiento de octava nota a nota que destruía el contorno melódico, armonización puramente interválica sin referencia a los grados diatónicos de la escala, ratios de séptima rígidos (`7/4`), así como divergencias en `baseBpm` y `hashCode`.

## Decisión
1. Agrupar las notas melódicas en frases lógicas y calcular el desplazamiento de octava mediante la mediana de la frase.
2. Resolver los acordes de acompañamiento a partir de los grados diatónicos de la tonalidad y escala (`Key`/`Scale`).
3. Seleccionar dinámicamente el ratio de séptima menor según el contexto armónico (séptima armónica vs. diatónica funcional).
4. Estandarizar `baseBpm` y migrar `hashCode` al uso robusto de `Object.hash`.

## Consecuencias
- Mejora significativa en la coherencia pedagógica y acústica de los arreglos generados automáticamente.
- Cero regresiones en la suite de pruebas unitarias.
