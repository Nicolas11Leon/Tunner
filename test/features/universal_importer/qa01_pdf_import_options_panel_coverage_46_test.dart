import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/universal_importer/domain/omr_recognition_options.dart';
import 'package:tunner/features/universal_importer/domain/pdf_import_options.dart';
import 'package:tunner/features/universal_importer/presentation/pdf_import_options_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('forwards page, repeat and OMR option changes', (tester) async {
    tester.view.physicalSize = const Size(900, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());

    String? firstPage;
    String? lastPage;
    PdfRepeatPolicy? repeatPolicy;
    final options = <OmrRecognitionOptions>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PdfImportOptionsPanel(
              onFirstPage: (value) => firstPage = value,
              onLastPage: (value) => lastPage = value,
              onPolicy: (value) => repeatPolicy = value,
              policy: PdfRepeatPolicy.preserve,
              omrOptions: const OmrRecognitionOptions(),
              onOmrOptions: options.add,
              diagnostic: 'El rango excede el PDF disponible.',
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Opciones avanzadas de PDF'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('pdf_first_page')), '2');
    await tester.enterText(find.byKey(const Key('pdf_last_page')), '8');
    expect(firstPage, '2');
    expect(lastPage, '8');
    expect(find.text('El rango excede el PDF disponible.'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<PdfRepeatPolicy>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expandir dos pasadas').last);
    await tester.pumpAndSettle();
    expect(repeatPolicy, PdfRepeatPolicy.expand);

    await tester.tap(find.byKey(const Key('omr_profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Precisión').last);
    await tester.pumpAndSettle();
    expect(options.last.profile, OmrRecognitionProfile.precision);
    expect(options.last.confidenceThreshold, 0.8);

    await tester.tap(find.byKey(const Key('omr_group_staves')));
    await tester.pump();
    expect(options.last.groupStaves, isFalse);
    expect(options.last.detectVoices, isTrue);

    await tester.tap(find.byKey(const Key('omr_detect_voices')));
    await tester.pump();
    expect(options.last.detectVoices, isFalse);
    expect(options.last.groupStaves, isTrue);

    await tester.tap(find.byKey(const Key('omr_review_low_confidence')));
    await tester.pump();
    expect(options.last.requireReviewBelowThreshold, isFalse);

    final threshold = find.byKey(const Key('omr_confidence_threshold'));
    await tester.ensureVisible(threshold);
    await tester.drag(threshold, const Offset(80, 0));
    await tester.pump();
    expect(options.last.confidenceThreshold, isNot(0.8));
  });

  testWidgets('omits optional diagnostic when there is no error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PdfImportOptionsPanel(
            onFirstPage: (_) {},
            onLastPage: (_) {},
            onPolicy: (_) {},
            policy: PdfRepeatPolicy.preserve,
            omrOptions: const OmrRecognitionOptions(),
            onOmrOptions: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Opciones avanzadas de PDF'));
    await tester.pumpAndSettle();
    expect(find.text('El rango excede el PDF disponible.'), findsNothing);
  });
}
