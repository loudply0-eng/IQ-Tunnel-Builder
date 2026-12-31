import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/app_theme.dart';

void main() {
  test('offers a broad set of distinct accent colors', () {
    expect(appThemePalettes.length, greaterThanOrEqualTo(12));
    expect(
      appThemePalettes.map((palette) => palette.color.value).toSet().length,
      appThemePalettes.length,
    );
  });

  test('selected palette check has strong contrast on every swatch', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance();
      final y = b.computeLuminance();
      return x >= y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
    }

    for (final palette in appThemePalettes) {
      final check = appThemePaletteCheckColor(palette.color);
      expect(check == Colors.black || check == Colors.white, isTrue);
      expect(ratio(check, palette.color), greaterThanOrEqualTo(4.5),
          reason: 'Selected check on ${palette.id}');
      expect(ratio(check, palette.color),
          greaterThanOrEqualTo(ratio(Colors.white, palette.color)));
    }
    expect(appThemePaletteCheckColor(const Color(0xFFFFB000)), Colors.black);
    expect(appThemePaletteCheckColor(const Color(0xFF3F51B5)), Colors.white);
  });

  test('builds matching light and dark themes for the selected accent', () {
    const accent = Color(0xFF2196F3);
    final light = buildIqTunnelTheme(Brightness.light, accent);
    final dark = buildIqTunnelTheme(Brightness.dark, accent);

    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
  });
}
