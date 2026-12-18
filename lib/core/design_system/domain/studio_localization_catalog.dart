enum StudioLanguage { es, en }

/// Dynamic Spanish / English localization catalog for core studio UI strings
/// (pure Dart, zero Flutter UI imports in `domain/`).
class StudioLocalizationCatalog {
  StudioLocalizationCatalog({StudioLanguage initialLanguage = StudioLanguage.es})
    : _language = initialLanguage;

  StudioLanguage _language;
  final List<void Function()> _listeners = <void Function()>[];

  StudioLanguage get language => _language;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void setLanguage(StudioLanguage next) {
    if (_language == next) return;
    _language = next;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  static const Map<String, Map<StudioLanguage, String>> _strings = {
    'transport_play': {StudioLanguage.es: 'Reproducir', StudioLanguage.en: 'Play'},
    'transport_stop': {StudioLanguage.es: 'Detener', StudioLanguage.en: 'Stop'},
    'transport_loop': {StudioLanguage.es: 'Bucle A-B', StudioLanguage.en: 'A-B Loop'},
    'module_tuner': {StudioLanguage.es: 'Afinador', StudioLanguage.en: 'Tuner'},
    'module_dj_console': {StudioLanguage.es: 'Consola DJ', StudioLanguage.en: 'DJ Console'},
    'module_modular_rack': {StudioLanguage.es: 'Rack Modular', StudioLanguage.en: 'Modular Rack'},
    'module_score_editor': {StudioLanguage.es: 'Editor de Partituras', StudioLanguage.en: 'Score Editor'},
    'settings_language': {StudioLanguage.es: 'Idioma', StudioLanguage.en: 'Language'},
  };

  String translate(String key) {
    final entry = _strings[key];
    if (entry == null) return key;
    return entry[_language] ?? key;
  }
}
