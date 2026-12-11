# Precisión de interpolación de tono TUNER-01

- **ID:** DOC-DSP-2026-693
- **Estado:** Draft
- **Creación / modificación:** 2026-12-11
- **Fase:** Global
- **Autor:** Equipo Tunner

## 1. Resumen ejecutivo

Se evalúa la estabilidad de MPM en ventanas de una nota sostenida y la precisión de su máximo submuestra. La tolerancia de 0,2 cents solo se puede afirmar para señales, ventanas y niveles de ruido verificados.

## 2. Contexto y fundamento

MPM ya calcula la NSDF y selecciona el primer pico suficientemente claro. Para muestras adyacentes α, β, γ de un máximo, la parábola da δ=(α−γ)/(2(α−2β+γ)) y el periodo estimado es τ+δ; f=fs/(τ+δ), y error=1200 log₂(f/f₀) cents. Esta aproximación no garantiza precisión universal para señales ruidosas o parciales inarmónicos. El refinamiento Lanczos existente usa radio 8 y paso 1/8 de muestra; sobre 2 kHz se busca el máximo de la DTFT con ventana Hann. YIN no está conectado en esta versión.

## 3. Especificación funcional

- REQ-01: conservar la selección de octava, rechazo de silencio y API del MPM.
- REQ-02: medir error y dispersión en ventanas sostenidas sintéticas con fase variable, frecuencias y tasas documentadas.
- REQ-03: no presentar 0,2 cents como garantía para ruido, polifonía o señales acústicas reales sin evidencia.
- Casos límite: silencio, entrada fuera de rango, fundamental débil y señales no periódicas conservan las políticas existentes.

## 4. Diseño técnico

Dominio: MPM puro Dart y pruebas deterministas; sin contratos ni dependencias nuevas. Infraestructura: sin cambios en captura ni buffers. Presentación: sin cambios. La interpolación no debe introducir estado ni reservas proporcionales a la ventana en régimen estable.

## 5. Rendimiento

No se altera la arquitectura de procesamiento. La meta de latencia de extremo a extremo ≤10 ms y consumo de CPU/memoria requieren medición en dispositivo; no se infieren de pruebas unitarias.

## 6. Validación

Medir tasas de 44,1/48 kHz y rango A0–C8; comprobar ventanas con distintas fases y pruebas de regresión acústica, `flutter analyze` y `flutter test`. Registrar hipótesis y resultados, incluyendo limitaciones y fallos. La cobertura, estrés y latencia de hardware no quedan establecidos por pruebas sintéticas.

## 7. Referencias

- McLeod y Wyvill, [A Smarter Way to Find Pitch](https://www.cs.otago.ac.nz/graphics/Geoff/tartini/papers/A_Smarter_Way_to_Find_Pitch.pdf), 2005.
- `docs/03_technical_specifications/fft_nsdf_adaptive_window_and_backlog_specification.md`.

## 8. Estabilidad configurable

El valor persistido `pitchSmoothingMs` admite 0–500 ms; valores ausentes o inválidos usan 0. Con T>0, `α = 1 − exp(−H/(fs T))` y `y = y + α(x−y)` en log₂ de frecuencia; H es el número de muestras transcurridas desde la evaluación anterior, fs la tasa efectiva y T la constante de tiempo en segundos. En señal constante, el error residual ideal baja a e⁻¹ tras T. Con T=0 se omite el filtro. Reinicio en tono inválido, pérdida de lock, cambio de configuración y salto superior a 10 cents respecto a la salida; el umbral es una heurística de transición, no una garantía contra cambios de nota o ruido. Los valores 50 y 150 ms representan compromisos seleccionables, no límites acústicos garantizados.
