import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_parser.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_semantic_validator.dart';
import 'package:tunner/core/dsl/domain/tunner_dsl_compiler.dart';
import 'package:tunner/core/domain/theory/full_song_score.dart';

void main() {
  group('A2-US-5.9 DSL Validated, Expanded and Compilable Tests', () {
    test(
      'semantic validation rejects negative durations, zero denominators, and invalid pitches without silent fallbacks',
      () {
        final source = '''
        tempo 120;
        meter 4/4;
        key C maj;
        note X99 -1/4;
        note C4 1/0;
      ''';

        final parser = TunnerDslParser();
        final parseResult = parser.parse(source);
        expect(parseResult.program, isNotNull);

        final validator = TunnerDslSemanticValidator();
        final validationResult = validator.validate(parseResult.program!);

        expect(validationResult.hasErrors, isTrue);
        expect(validationResult.diagnostics, isNotEmpty);

        final messages = validationResult.diagnostics
            .map((d) => d.message)
            .join(' | ')
            .toLowerCase();
        expect(messages, contains('altura'));
        expect(messages, contains('duracion'));
      },
    );

    test(
      'expanded grammar parses track, key, meter, voice, tuplet, vel, ties, and articulations',
      () {
        final source = '''
        tempo 100;
        meter 3/4;
        key G maj;
        track Piano {
          voice melody {
            vel 90;
            tuplet 3/2 {
              note C4 1/4 staccato;
              note D4 1/4 accent;
              note E4 1/4 tenuto;
            }
            note F4 1/2 ~;
          }
        }
      ''';

        final parser = TunnerDslParser();
        final parseResult = parser.parse(source);
        expect(parseResult.isSuccess, isTrue);

        final validator = TunnerDslSemanticValidator();
        final validationResult = validator.validate(parseResult.program!);
        expect(validationResult.hasErrors, isFalse);

        final compiler = TunnerDslCompiler();
        final FullSongScore score = compiler.compile(parseResult.program!);
        expect(score, isNotNull);
        expect(score.parts, isNotEmpty);
      },
    );
  });
}
