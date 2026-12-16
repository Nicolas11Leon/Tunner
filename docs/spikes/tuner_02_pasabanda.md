# Spike TUNER-02: respuesta de pasa-banda

Se evaluó una cascada de dos secciones biquad Butterworth con las fórmulas del [Audio EQ Cookbook del W3C](https://www.w3.org/TR/audio-eq-cookbook/). Para fs=48000 Hz, cortes de 74 y 1000 Hz y Q=1/√2, la evaluación compleja de la función de transferencia predice -34,77 dB a 10 Hz, -0,09 dB a 200 Hz y -28,58 dB a 5000 Hz. Esto es un cálculo de respuesta, no una medición de CPU o latencia. La precisión real se valida con señales PCM y el detector existente.
