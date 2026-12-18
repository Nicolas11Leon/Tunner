import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/studio_notification_center.dart';

void main() {
  test('StudioNotificationCenter records bounded history and active toast', () {
    final center = StudioNotificationCenter(maxHistory: 2);
    center.push(
      message: 'XRUN detected',
      severity: StudioNoticeSeverity.warning,
    );
    center.push(message: 'Corrupt WAV', severity: StudioNoticeSeverity.error);
    center.push(message: 'Saved', severity: StudioNoticeSeverity.info);

    expect(center.history.length, 2);
    expect(center.activeToast?.message, 'Saved');
    center.dismissToast();
    expect(center.activeToast, isNull);
  });
}
