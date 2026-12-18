import 'package:flutter/material.dart';

enum StudioViewportTier { compactPhone, tabletNarrow, desktopWide }

/// Breakpoint classifier preventing horizontal overflows at widths < 1024 px.
class ResponsiveStudioBreakpoint {
  const ResponsiveStudioBreakpoint._();

  static const double phoneMaxWidth = 600.0;
  static const double tabletMaxWidth = 1024.0;

  static StudioViewportTier classify(double width) {
    if (width < phoneMaxWidth) return StudioViewportTier.compactPhone;
    if (width < tabletMaxWidth) return StudioViewportTier.tabletNarrow;
    return StudioViewportTier.desktopWide;
  }

  static bool shouldShowSidePanelsInline(double width) =>
      width >= tabletMaxWidth;
}

class ResponsiveStudioPane extends StatelessWidget {
  const ResponsiveStudioPane({
    super.key,
    required this.wideBuilder,
    required this.narrowBuilder,
  });

  final WidgetBuilder wideBuilder;
  final WidgetBuilder narrowBuilder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (ResponsiveStudioBreakpoint.shouldShowSidePanelsInline(
          constraints.maxWidth,
        )) {
          return wideBuilder(context);
        }
        return narrowBuilder(context);
      },
    );
  }
}
