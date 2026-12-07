import 'dart:isolate';
import 'package:flutter/services.dart';

import '../../../../core/notation/smufl_font_metadata.dart';

/// Registro activo en memoria de los metadatos metricos SMuFL para Bravura.
class SmuflMetadataRegistry {
  SmuflMetadataRegistry._();

  static SmuflFontMetadata _current = SmuflFontMetadata.bravuraFallback;
  static bool _isLoadedFromAsset = false;

  /// Instancia actual de metadatos SMuFL (usa respaldo sincrono hasta completar carga).
  static SmuflFontMetadata get current => _current;

  /// Indica si los metadatos completos de `bravura_metadata.json` ya fueron cargados.
  static bool get isLoadedFromAsset => _isLoadedFromAsset;

  /// Actualiza la instancia global de metadatos SMuFL.
  static void setMetadata(SmuflFontMetadata metadata, {bool fromAsset = true}) {
    _current = metadata;
    _isLoadedFromAsset = fromAsset;
  }

  /// Restablece el registro al respaldo sincrono para aislamiento entre pruebas.
  static void resetToFallback() {
    _current = SmuflFontMetadata.bravuraFallback;
    _isLoadedFromAsset = false;
  }
}

/// Cargador de la fuente oficial Bravura (`Bravura.otf`) y sus metadatos SMuFL (`bravura_metadata.json`).
class BravuraFontLoader {
  const BravuraFontLoader._();

  static const String fontFamily = 'Bravura';
  static const String fontAssetPath = 'assets/fonts/Bravura.otf';
  static const String metadataAssetPath = 'assets/fonts/bravura_metadata.json';
  static const String licenseAssetPath = 'assets/fonts/OFL_Bravura.txt';

  static Future<SmuflFontMetadata>? _inFlightLoad;
  static bool _fontLoaded = false;
  static int _fontLoadEpoch = 0;

  /// Epoca incremental de carga de fuente para invalidar caches de `TextPainter` previos.
  static int get fontLoadEpoch => _fontLoadEpoch;

  /// Carga `bravura_metadata.json` desde [bundle] (o [rootBundle]) y opcionalmente
  /// registra `Bravura.otf` en [FontLoader] para asegurar disponibilidad en pruebas headless.
  static Future<SmuflFontMetadata> ensureLoaded({
    AssetBundle? bundle,
    bool loadFont = false,
  }) async {
    final effectiveBundle = bundle ?? rootBundle;

    if (loadFont && !_fontLoaded) {
      await loadFontIntoFlutter(bundle: effectiveBundle);
    }

    if (SmuflMetadataRegistry.isLoadedFromAsset) {
      return SmuflMetadataRegistry.current;
    }

    final pending = _inFlightLoad;
    if (pending != null) {
      return pending;
    }

    final future = _loadMetadataInternal(effectiveBundle);
    _inFlightLoad = future;
    try {
      return await future;
    } finally {
      _inFlightLoad = null;
    }
  }

  static Future<SmuflFontMetadata> _loadMetadataInternal(
    AssetBundle bundle, {
    bool runInIsolate = true,
  }) async {
    final jsonStr = await bundle.loadString(metadataAssetPath);
    final SmuflFontMetadata metadata;
    if (runInIsolate) {
      metadata = await Isolate.run(
        () => SmuflFontMetadata.fromJsonString(jsonStr),
      );
    } else {
      metadata = SmuflFontMetadata.fromJsonString(jsonStr);
    }
    SmuflMetadataRegistry.setMetadata(metadata, fromAsset: true);
    return metadata;
  }

  /// Registra explicitamente `assets/fonts/Bravura.otf` en el motor grafico de Flutter.
  static Future<void> loadFontIntoFlutter({AssetBundle? bundle}) async {
    if (_fontLoaded) return;
    final effectiveBundle = bundle ?? rootBundle;
    final fontLoader = FontLoader(fontFamily);
    fontLoader.addFont(effectiveBundle.load(fontAssetPath));
    await fontLoader.load();
    _fontLoaded = true;
    _fontLoadEpoch++;
  }
}
