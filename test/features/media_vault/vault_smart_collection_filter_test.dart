import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/vault_smart_collection_filter.dart';

void main() {
  test(
    'VaultSmartCollectionFilter groups by BPM, Camelot key, and instrument',
    () {
      const library = [
        VaultSampleMeta(
          id: '1',
          title: 'Deep Bass',
          bpm: 124,
          camelotKey: '8A',
          instrument: 'synth',
        ),
        VaultSampleMeta(
          id: '2',
          title: 'Acoustic Guitar',
          bpm: 92,
          camelotKey: '9B',
          instrument: 'guitar',
        ),
        VaultSampleMeta(
          id: '3',
          title: 'House Chord',
          bpm: 126,
          camelotKey: '8A',
          instrument: 'synth',
        ),
      ];

      const rule = VaultSmartCollectionRule(
        name: 'House 8A Synths',
        minBpm: 120,
        maxBpm: 130,
        camelotKeys: {'8A'},
        instruments: {'synth'},
      );

      final matched = VaultSmartCollectionFilter.apply(library, rule);
      expect(matched.map((s) => s.id), ['1', '3']);
    },
  );
}
