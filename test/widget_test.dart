import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:octop_mobile/core/theme/octop_tokens.dart';

void main() {
  test('玫瑰浅色品牌色与旧版一致', () {
    final c = octopColors(OctopPalette.rose, false);
    expect(c.brand, const Color(0xFFE85D75));
    expect(c.bgPrimary, const Color(0xFFFFFFFF));
    expect(c.textPrimary, const Color(0xFF111827));
    expect(c.isDark, isFalse);
  });

  test('玫瑰暗色品牌色与旧版一致', () {
    final c = octopColors(OctopPalette.rose, true);
    expect(c.brand, const Color(0xFFF08B9A));
    expect(c.bgPage, const Color(0xFF0E0E0E));
    expect(c.textPrimary, const Color(0xE6FFFFFF));
    expect(c.isDark, isTrue);
  });

  test('八套配色在明暗下都有独立的品牌色', () {
    for (final p in OctopPalette.values) {
      final light = octopColors(p, false);
      final dark = octopColors(p, true);
      expect(light.onBrand, const Color(0xFFFFFFFF));
      expect(dark.textBrand, isNot(equals(light.textBrand)));
    }
  });
}
