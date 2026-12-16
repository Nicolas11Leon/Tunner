/// Comandos de transporte compartidos con un secuenciador de audio opcional.
abstract interface class ISequencerTransportPort {
  bool get isAvailable;

  int setBpm(double bpm);
  int setMeter(int numerator, int denominator);
  int play();
  int pause();
  int stop();
}
