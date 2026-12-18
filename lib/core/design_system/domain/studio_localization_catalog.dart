import 'package:flutter/foundation.dart';

enum StudioLanguage { es, en }

/// Dynamic Spanish / English localization catalog for core studio UI strings.
class StudioLocalizationCatalog extends ChangeNotifier {
  StudioLocalizationCatalog({
    StudioLanguage initialLanguage = StudioLanguage.es,
  }) : _language = initialLanguage;

  StudioLanguage _language;
  StudioLanguage get language => _language;

  void setLanguage(StudioLanguage next) {
    if (_language == next) return;
    _language = next;
    notifyListeners();
  }

  static const Map<String, Map<StudioLanguage, String>> _strings = {
    'transport_play': {
      StudioLanguage.es: 'Reproducir',
      StudioLanguage.en: 'Play',
    },
    'transport_stop': {StudioLanguage.es: 'Detener', StudioLanguage.en: 'Stop'},
    'transport_loop': {
      StudioLanguage.es: 'Bucle A-B',
      StudioLanguage.en: 'A-B Loop',
    },
    'module_tuner': {StudioLanguage.es: 'Afinador', StudioLanguage.en: 'Tuner'},
    'module_dj_console': {
      StudioLanguage.es: 'Consola DJ',
      StudioLanguage.en: 'DJ Console',
    },
    'module_modular_rack': {
      StudioLanguage.es: 'Rack Modular',
      StudioLanguage.en: 'Modular Rack',
    },
    'module_score_editor': {
      StudioLanguage.es: 'Editor de Partituras',
      StudioLanguage.en: 'Score Editor',
    },
    'settings_language': {
      StudioLanguage.es: 'Idioma',
      StudioLanguage.en: 'Language',
    },
  };

  String translate(String key) {
    final entry = _strings[key];
    if (entry == null) return key;
    return entry[_language] ?? key;
  }
}
