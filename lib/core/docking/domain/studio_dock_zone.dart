/// Zonas de anclaje para el sistema de acoplamiento y partición de ventanas tipo DAW.
enum StudioDockZone {
  /// Zona central principal (ocupa el espacio de trabajo primario).
  center,

  /// Panel dividido a la izquierda (columna vertical).
  left,

  /// Panel dividido a la derecha (columna vertical).
  right,

  /// Panel inferior acoplado (fila horizontal inferior).
  bottom,

  /// Ventana flotante desacoplada e independiente.
  floating,
}

extension StudioDockZoneExtension on StudioDockZone {
  String get displayName {
    switch (this) {
      case StudioDockZone.center:
        return 'Centro / Principal';
      case StudioDockZone.left:
        return 'Panel Izquierdo';
      case StudioDockZone.right:
        return 'Panel Derecho';
      case StudioDockZone.bottom:
        return 'Panel Inferior';
      case StudioDockZone.floating:
        return 'Ventana Flotante';
    }
  }
}

/// Dirección de acoplamiento fluido al arrastrar un módulo sobre una zona.
enum StudioDockDropDirection { left, right, top, bottom, center }

extension StudioDockDropDirectionExtension on StudioDockDropDirection {
  /// Etiqueta direccional en español mostrada en la vista previa animada.
  String get previewLabel {
    switch (this) {
      case StudioDockDropDirection.left:
        return 'Acoplar a la izquierda';
      case StudioDockDropDirection.right:
        return 'Acoplar a la derecha';
      case StudioDockDropDirection.top:
        return 'Acoplar arriba';
      case StudioDockDropDirection.bottom:
        return 'Acoplar abajo';
      case StudioDockDropDirection.center:
        return 'Reemplazar / Apilar';
    }
  }

  /// Resuelve la zona destino canónica para una dirección dada.
  StudioDockZone resolveTargetZone(StudioDockZone fallbackZone) {
    switch (this) {
      case StudioDockDropDirection.left:
        return StudioDockZone.left;
      case StudioDockDropDirection.right:
        return StudioDockZone.right;
      case StudioDockDropDirection.top:
        return StudioDockZone.center;
      case StudioDockDropDirection.bottom:
        return StudioDockZone.bottom;
      case StudioDockDropDirection.center:
        return fallbackZone;
    }
  }
}
