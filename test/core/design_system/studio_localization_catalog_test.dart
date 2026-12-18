import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/design_system/domain/studio_localization_catalog.dart';

void main() {
  test('StudioLocalizationCatalog switches dynamically between ES and EN', () {
    final i18n = StudioLocalizationCatalog(initialLanguage: StudioLanguage.es);
    var notifications = 0;
    i18n.addListener(() => notifications++);

    expect(i18n.translate('transport_play'), 'Reproducir');
    i18n.setLanguage(StudioLanguage.en);
    expect(i18n.translate('transport_play'), 'Play');
    expect(notifications, 1);
  });
}
