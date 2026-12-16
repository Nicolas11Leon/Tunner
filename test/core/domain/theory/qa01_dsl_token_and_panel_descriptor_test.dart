import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/docking/domain/studio_dock_zone.dart';
import 'package:tunner/core/docking/domain/studio_panel_descriptor.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_token.dart';

void main() {
  group('TunnerDslToken value contract', () {
    const token = TunnerDslToken(
      type: TunnerDslTokenType.keywordNote,
      lexeme: 'note',
      literal: 'Do4',
      line: 3,
      column: 8,
    );

    test('compares every source position and value field', () {
      const equivalent = TunnerDslToken(
        type: TunnerDslTokenType.keywordNote,
        lexeme: 'note',
        literal: 'Do4',
        line: 3,
        column: 8,
      );
      const different = TunnerDslToken(
        type: TunnerDslTokenType.keywordNote,
        lexeme: 'note',
        literal: 'Re4',
        line: 3,
        column: 8,
      );
      const differentLine = TunnerDslToken(
        type: TunnerDslTokenType.keywordNote,
        lexeme: 'note',
        literal: 'Do4',
        line: 4,
        column: 8,
      );
      const differentColumn = TunnerDslToken(
        type: TunnerDslTokenType.keywordNote,
        lexeme: 'note',
        literal: 'Do4',
        line: 3,
        column: 9,
      );

      expect(token, equivalent);
      expect(token.hashCode, equivalent.hashCode);
      final tokenSet = <TunnerDslToken>{token};
      tokenSet.add(equivalent);
      expect(tokenSet, hasLength(1));
      expect(token, isNot(different));
      expect(token, isNot(differentLine));
      expect(token, isNot(differentColumn));
      expect(token, isNot('note'));
      expect(
        token.toString(),
        'Token(TunnerDslTokenType.keywordNote, "note", l:3, c:8)',
      );
    });
  });

  group('StudioPanelDescriptor copy contract', () {
    test('provides defaults and preserves omitted values when copied', () {
      const descriptor = StudioPanelDescriptor(id: 'mixer', title: 'Mixer');

      expect(descriptor.subtitle, '');
      expect(descriptor.iconKey, 'panel');
      expect(descriptor.currentZone, StudioDockZone.center);
      expect(descriptor.isClosable, isTrue);
      expect(descriptor.isDetachable, isTrue);

      final renamed = descriptor.copyWith(title: 'Console');
      expect(renamed.id, 'mixer');
      expect(renamed.title, 'Console');
      expect(renamed.subtitle, '');
      expect(renamed.iconKey, 'panel');
      expect(renamed.currentZone, StudioDockZone.center);
      expect(renamed.isClosable, isTrue);
      expect(renamed.isDetachable, isTrue);
    });

    test('replaces panel placement and lifecycle options together', () {
      const descriptor = StudioPanelDescriptor(
        id: 'inspector',
        title: 'Inspector',
      );

      final detached = descriptor.copyWith(
        id: 'detached-inspector',
        subtitle: 'Properties',
        iconKey: 'tune',
        currentZone: StudioDockZone.right,
        isClosable: false,
        isDetachable: false,
      );

      expect(detached.id, 'detached-inspector');
      expect(detached.title, 'Inspector');
      expect(detached.subtitle, 'Properties');
      expect(detached.iconKey, 'tune');
      expect(detached.currentZone, StudioDockZone.right);
      expect(detached.isClosable, isFalse);
      expect(detached.isDetachable, isFalse);
    });
  });
}
