import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contraste mínimo de un icono con su fondo (WCAG 2.2, criterio 1.4.11).
const double minimumIconContrast = 3;

/// Parte de los píxeles que se toma como trazo marcado del icono.
///
/// El aspa ocupa un 11,6 % de su cuadro a 18 píxeles y el suavizado de bordes
/// aclara casi todos los suyos aunque su color sea el correcto. Con un 2 % se
/// mide el color del trazo sin depender de un solo píxel.
const double _boldestShare = 0.02;

/// Carga el tipo de letra y las imágenes reales de los iconos en pantalla.
///
/// Sin esto se mediría el rectángulo que el entorno de pruebas dibuja en lugar
/// de cada glifo, y un PNG aún sin decodificar pasaría por invisible.
Future<void> loadRealIcons(WidgetTester tester) async {
  await tester.runAsync(() async {
    final font = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await font.load();
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();
}

/// Contraste, ya pintado, entre el trazo más marcado de [icon] y su fondo.
///
/// El fondo es el color más repetido dentro del cuadro del icono.
Future<double> paintedIconContrast(WidgetTester tester, Finder icon) async {
  final scale = tester.view.devicePixelRatio;
  final box = tester.getRect(icon);
  final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
  final pixels = (await tester.runAsync(() async {
    final image = await layer.toImage(box.topLeft * scale & box.size * scale);
    final bytes = await image.toByteData();
    image.dispose();
    return bytes!.buffer.asUint32List();
  }))!;

  final repeats = <int, int>{};
  for (final pixel in pixels) {
    repeats.update(pixel, (count) => count + 1, ifAbsent: () => 1);
  }
  final background = repeats.entries
      .reduce((a, b) => a.value >= b.value ? a : b)
      .key;
  final contrasts = [
    for (final pixel in pixels) _contrast(_color(pixel), _color(background)),
  ]..sort((a, b) => b.compareTo(a));
  return contrasts[(contrasts.length * _boldestShare).floor()];
}

/// Imágenes que un lector de pantalla anunciaría sin decir qué son.
List<SemanticsNode> unnamedImages(WidgetTester tester) {
  final unnamed = <SemanticsNode>[];
  bool visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.flagsCollection.isImage &&
        data.label.isEmpty &&
        data.tooltip.isEmpty) {
      unnamed.add(node);
    }
    node.visitChildren(visit);
    return true;
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return unnamed;
}

/// Color de un píxel RGBA leído como entero de 32 bits de esta máquina.
Color _color(int pixel) {
  final rgba = ByteData(4)..setUint32(0, pixel, Endian.host);
  return Color.fromARGB(
    rgba.getUint8(3),
    rgba.getUint8(0),
    rgba.getUint8(1),
    rgba.getUint8(2),
  );
}

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return (math.max(first, second) + 0.05) / (math.min(first, second) + 0.05);
}
