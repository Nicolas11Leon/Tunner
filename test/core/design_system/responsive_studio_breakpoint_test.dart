import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/presentation/responsive_studio_breakpoint.dart';

void main() {
  test('ResponsiveStudioBreakpoint classifies <600, <1024, and >=1024', () {
    expect(
      ResponsiveStudioBreakpoint.classify(480),
      StudioViewportTier.compactPhone,
    );
    expect(
      ResponsiveStudioBreakpoint.classify(820),
      StudioViewportTier.tabletNarrow,
    );
    expect(
      ResponsiveStudioBreakpoint.classify(1280),
      StudioViewportTier.desktopWide,
    );
  });

  testWidgets(
    'ResponsiveStudioPane switches cleanly without overflow < 1024px',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 800,
            child: ResponsiveStudioPane(
              wideBuilder: (_) => const Text('Wide'),
              narrowBuilder: (_) => const Text('Narrow'),
            ),
          ),
        ),
      );
      expect(find.text('Narrow'), findsOneWidget);
    },
  );
}
