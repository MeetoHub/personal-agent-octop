import 'package:material_ui/material_ui.dart';

import 'octop_tokens.dart';

ThemeData buildOctopTheme(OctopColors c) {
  final brightness = c.isDark ? Brightness.dark : Brightness.light;
  final base = ThemeData(brightness: brightness, useMaterial3: true);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.brand,
    onPrimary: c.onBrand,
    secondary: c.info,
    onSecondary: c.onBrand,
    error: c.danger,
    onError: c.onBrand,
    surface: c.surface,
    onSurface: c.textPrimary,
  ).copyWith(
    primaryContainer: c.isDark ? c.brandSoft : c.brandLight,
    onPrimaryContainer: c.isDark ? c.textBrand : c.brand,
    secondaryContainer: c.isDark ? c.bgTertiary : c.bgSecondary,
    onSecondaryContainer: c.textPrimary,
    tertiary: c.isDark ? c.warning : c.warningText,
    onTertiary: c.onBrand,
    surfaceContainerLowest: c.bgPrimary,
    surfaceContainerLow: c.bgPrimary,
    surfaceContainer: c.bgPrimary,
    surfaceContainerHigh: c.bgSecondary,
    surfaceContainerHighest: c.bgTertiary,
    onSurfaceVariant: c.textSecondary,
    outline: c.borderPrimary,
    outlineVariant: c.borderSecondary,
    errorContainer: c.danger.withValues(alpha: 0.08),
    onErrorContainer: c.danger,
    scrim: Colors.black,
  );

  return base.copyWith(
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    dividerColor: c.borderSecondary,
    textTheme: octopTextTheme(base.textTheme),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.onBrand
            : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.brand
            : c.bgTertiary,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? c.brand
            : c.borderInput,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.brand,
      selectionColor: c.brandBg,
      selectionHandleColor: c.brand,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.isDark ? c.bgTertiary : c.bgPrimary,
      contentTextStyle: TextStyle(color: c.textPrimary, fontSize: 13),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bgElevated,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.bgElevated,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
  );
}

TextTheme octopTextTheme(TextTheme base) => base.copyWith(
      // 页面大标题：22 / 30
      headlineMedium: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 22,
        height: 30 / 22,
        letterSpacing: 0,
      ),
      // 卡片/区块标题：17 / 24
      headlineSmall: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 17,
        height: 24 / 17,
        letterSpacing: 0,
      ),
      // 列表项主文字：15 / 22
      titleMedium: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 15,
        height: 22 / 15,
        letterSpacing: 0,
      ),
      // 次级标题：13 / 19
      titleSmall: const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 13,
        height: 19 / 13,
        letterSpacing: 0,
      ),
      // 正文：15 / 23
      bodyLarge: const TextStyle(
        fontWeight: FontWeight.w400,
        fontSize: 15,
        height: 23 / 15,
        letterSpacing: 0,
      ),
      bodyMedium: const TextStyle(
        fontWeight: FontWeight.w400,
        fontSize: 15,
        height: 23 / 15,
        letterSpacing: 0,
      ),
      // 辅助说明：13 / 19
      bodySmall: const TextStyle(
        fontWeight: FontWeight.w400,
        fontSize: 13,
        height: 19 / 13,
        letterSpacing: 0,
      ),
      // 按钮文字：15 / 20
      labelLarge: const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 15,
        height: 20 / 15,
        letterSpacing: 0,
      ),
      // 标签/胶囊：13 / 18
      labelMedium: const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 13,
        height: 18 / 13,
        letterSpacing: 0,
      ),
      // 角标/极小字：11 / 16
      labelSmall: const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 11,
        height: 16 / 11,
        letterSpacing: 0,
      ),
    );

extension OctopThemeX on BuildContext {
  OctopColors get octop => Theme.of(this).extension<OctopColors>()!;
}
