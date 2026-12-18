import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'QA-13 release workflow packages Linux .deb/.AppImage, Android .apk/.aab, and SHA256SUMS',
    () {
      final workflow = File('.github/workflows/release.yml');
      expect(workflow.existsSync(), isTrue);
      final content = workflow.readAsStringSync();

      expect(content.contains('Tunner-linux-x64.deb'), isTrue);
      expect(content.contains('Tunner-linux-x64.AppImage'), isTrue);
      expect(content.contains('Tunner-linux-arm64.deb'), isTrue);
      expect(content.contains('Tunner-android-universal.apk'), isTrue);
      expect(content.contains('Tunner-android.aab'), isTrue);
      expect(content.contains('sha256sum * > SHA256SUMS.txt'), isTrue);
    },
  );
}
