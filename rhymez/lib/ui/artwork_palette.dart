/// The colour of a cover.
///
/// A player that wears the colour of the song it is playing feels like it
/// belongs to that song. The colour is taken from the cover itself: the
/// average of its vivid pixels, darkened enough for white text to read well
/// on top of it.
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class ArtworkPalette {
  /// The colour that speaks for the cover, or null when there is no cover.
  static Future<Color?> dominant(String? path) async {
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!file.existsSync()) return null;

    try {
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 48,
        targetHeight: 48,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      if (data == null) return null;
      return _fromPixels(data.buffer.asUint8List(), data.lengthInBytes);
    } catch (_) {
      return null;
    }
  }

  /// The colour as the player's background.
  ///
  /// The hue of the cover is kept, but the colour is taken deep and a little
  /// muted, so the text on top of it stays readable.
  static Color backgroundFor(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withSaturation(hsl.saturation.clamp(0.0, 0.55))
        .withLightness(hsl.lightness.clamp(0.05, 0.22))
        .toColor();
  }

  /// The average of the vivid pixels of an image.
  ///
  /// A cover that is mostly grey or white has no colour of its own, so the
  /// average of all its pixels is used instead.
  static Color? _fromPixels(Uint8List pixels, int length) {
    var vividRed = 0.0;
    var vividGreen = 0.0;
    var vividBlue = 0.0;
    var vividCount = 0;
    var allRed = 0.0;
    var allGreen = 0.0;
    var allBlue = 0.0;
    var allCount = 0;

    for (var index = 0; index + 3 < length; index += 4) {
      final red = pixels[index];
      final green = pixels[index + 1];
      final blue = pixels[index + 2];
      final alpha = pixels[index + 3];
      if (alpha < 128) continue;

      allRed += red;
      allGreen += green;
      allBlue += blue;
      allCount++;

      final max = red > green ? (red > blue ? red : blue) : (green > blue ? green : blue);
      final min = red < green ? (red < blue ? red : blue) : (green < blue ? green : blue);
      if (max - min < 40 || max < 60) continue;

      vividRed += red;
      vividGreen += green;
      vividBlue += blue;
      vividCount++;
    }

    if (allCount == 0) return null;
    if (vividCount == 0) {
      return Color.fromARGB(
        255,
        (allRed / allCount).round(),
        (allGreen / allCount).round(),
        (allBlue / allCount).round(),
      );
    }
    return Color.fromARGB(
      255,
      (vividRed / vividCount).round(),
      (vividGreen / vividCount).round(),
      (vividBlue / vividCount).round(),
    );
  }
}
