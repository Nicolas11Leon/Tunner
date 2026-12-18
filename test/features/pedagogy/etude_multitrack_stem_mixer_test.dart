import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/pedagogy/domain/etude_multitrack_stem_mixer.dart';

void main() {
  test('EtudeMultitrackStemMixer handles independent gain, mute, and solo', () {
    final mixer = EtudeMultitrackStemMixer(etudeId: 'etude_01');
    mixer.setGain(EtudeStemChannel.drums, 0.7);
    expect(mixer.effectiveGain(EtudeStemChannel.drums), closeTo(0.7, 1e-6));

    mixer.toggleSolo(EtudeStemChannel.bass);
    expect(mixer.effectiveGain(EtudeStemChannel.drums), 0.0);
    expect(mixer.effectiveGain(EtudeStemChannel.bass), closeTo(0.85, 1e-6));

    mixer.toggleMute(EtudeStemChannel.bass);
    expect(mixer.effectiveGain(EtudeStemChannel.bass), 0.0);
  });
}
