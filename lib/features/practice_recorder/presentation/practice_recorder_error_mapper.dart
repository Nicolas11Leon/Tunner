import 'package:flutter/services.dart';

import '../../../core/audio/domain/i_studio_audio_input_engine.dart';

/// Mapea excepciones técnicas de captura o almacenamiento de tomas de práctica
/// a mensajes claros en español para el usuario final.
abstract final class PracticeRecorderErrorMapper {
  static const String permissionDeniedMessage =
      'Permiso de micrófono denegado. Habilítalo en los ajustes del sistema para grabar.';

  static const String pluginUnavailableMessage =
      'La grabadora de micrófono no está disponible en este dispositivo.';

  static const String genericStartFailureMessage =
      'No se pudo iniciar la grabación de audio. Verifica tu micrófono e inténtalo de nuevo.';

  static const String genericStopFailureMessage =
      'No se pudo guardar la grabación de práctica. Verifica el micrófono e inténtalo de nuevo.';

  static String describeStartError(Object error) {
    if (error is MicrophonePermissionDeniedException) {
      return permissionDeniedMessage;
    }
    if (error is MissingPluginException || error is UnimplementedError) {
      return pluginUnavailableMessage;
    }
    if (error is PlatformException) {
      final combined = '${error.code} ${error.message ?? ''}'.toLowerCase();
      if (_looksLikePermissionError(combined)) {
        return permissionDeniedMessage;
      }
      if (combined.contains('busy') ||
          combined.contains('in_use') ||
          combined.contains('in use')) {
        return 'El micrófono está ocupado por otra aplicación o proceso. Inténtalo de nuevo.';
      }
    }
    final text = error.toString().toLowerCase();
    if (_looksLikePermissionError(text)) {
      return permissionDeniedMessage;
    }
    if (error is AudioCaptureStartupException || error is StateError) {
      return genericStartFailureMessage;
    }
    return genericStartFailureMessage;
  }

  static String describeStopError(Object error) {
    if (error is MicrophonePermissionDeniedException) {
      return permissionDeniedMessage;
    }
    final text = error.toString().toLowerCase();
    if (_looksLikePermissionError(text)) {
      return permissionDeniedMessage;
    }
    return genericStopFailureMessage;
  }

  static bool _looksLikePermissionError(String text) {
    return text.contains('permiso') ||
        text.contains('permission') ||
        text.contains('denied') ||
        text.contains('denegado') ||
        text.contains('not authorized');
  }
}
