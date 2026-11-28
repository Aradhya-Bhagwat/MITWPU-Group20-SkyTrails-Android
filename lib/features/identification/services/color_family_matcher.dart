import 'package:material_ui/material_ui.dart';

/// Exact port of iOS `ColorFamilyMatcher.swift` and `GUIViewController.presetPalette`.
enum ColorFamily {
  red,
  orange,
  yellow,
  green,
  blue,
  purple,
  brown,
  white,
  black,
  grey,
}

class ColorFamilyMatcher {
  ColorFamilyMatcher._();

  /// 21 preset colors matching `GUIViewController.presetPalette`.
  static const List<Color> presetPalette = [
    Color(0xFF000000), // Black
    Color(0xFF4A4A4A), // Dark Grey
    Color(0xFF9B9B9B), // Grey
    Color(0xFFFFFFFF), // White
    Color(0xFF5D4037), // Dark Brown
    Color(0xFF8D6E63), // Brown
    Color(0xFFD7CCC8), // Tan/Buff
    Color(0xFFD32F2F), // Red
    Color(0xFFE64A19), // Red-Orange
    Color(0xFFF57C00), // Orange
    Color(0xFFFFB300), // Amber/Gold
    Color(0xFFFBC02D), // Yellow
    Color(0xFFAFB42B), // Olive
    Color(0xFF388E3C), // Green
    Color(0xFF00796B), // Teal
    Color(0xFF0288D1), // Light Blue
    Color(0xFF1976D2), // Blue
    Color(0xFF303F9F), // Indigo
    Color(0xFF7B1FA2), // Purple
    Color(0xFFC2185B), // Magenta/Pink
    Color(0xFFFF80AB), // Light Pink
  ];

  static const Map<ColorFamily, Set<ColorFamily>> _adjacency = {
    ColorFamily.red: {ColorFamily.orange, ColorFamily.brown, ColorFamily.purple},
    ColorFamily.orange: {ColorFamily.red, ColorFamily.yellow, ColorFamily.brown},
    ColorFamily.yellow: {ColorFamily.orange, ColorFamily.green, ColorFamily.brown},
    ColorFamily.green: {ColorFamily.yellow, ColorFamily.blue},
    ColorFamily.blue: {ColorFamily.green, ColorFamily.purple, ColorFamily.grey},
    ColorFamily.purple: {ColorFamily.red, ColorFamily.blue},
    ColorFamily.brown: {ColorFamily.red, ColorFamily.orange, ColorFamily.yellow, ColorFamily.grey, ColorFamily.black},
    ColorFamily.white: {ColorFamily.grey, ColorFamily.yellow},
    ColorFamily.black: {ColorFamily.grey, ColorFamily.brown},
    ColorFamily.grey: {ColorFamily.white, ColorFamily.black, ColorFamily.blue, ColorFamily.brown},
  };

  static String toHex(Color color) {
    final argb = color.toARGB32();
    final rgb = argb & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static Color? fromHex(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    var cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) cleaned = 'FF$cleaned';
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) return null;
    return Color(parsed);
  }

  static ColorFamily familyOf(Color color) {
    final hsv = HSVColor.fromColor(color);
    final h = hsv.hue / 360.0; // 0.0..1.0
    final s = hsv.saturation;
    final b = hsv.value;

    if (b < 0.15) return ColorFamily.black;
    if (s < 0.15 && b > 0.85) return ColorFamily.white;
    if (s < 0.15) return ColorFamily.grey;
    if (((h >= 0.0 && h <= 0.12) || h >= 0.95) && b < 0.6 && s > 0.2) {
      return ColorFamily.brown;
    }

    if (h < 0.05 || h >= 0.96) return ColorFamily.red;
    if (h < 0.12) return ColorFamily.orange;
    if (h < 0.19) return ColorFamily.yellow;
    if (h < 0.45) return ColorFamily.green;
    if (h < 0.70) return ColorFamily.blue;
    if (h < 0.80) return ColorFamily.purple;
    return ColorFamily.red; // Pink / magenta maps to red
  }

  /// Returns 10 for exact family match, 5 for adjacent family, 0 otherwise.
  static int points({required String userHex, required String birdHex}) {
    final userColor = fromHex(userHex);
    final birdColor = fromHex(birdHex);
    if (userColor == null || birdColor == null) return 0;

    final userFamily = familyOf(userColor);
    final birdFamily = familyOf(birdColor);
    if (userFamily == birdFamily) return 10;
    if (_adjacency[userFamily]?.contains(birdFamily) == true) return 5;
    return 0;
  }
}
