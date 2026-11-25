import 'package:material_ui/material_ui.dart';

/* ───────────────────────── 品牌配色 ─────────────────────────
 * 8 套配色，键名与本体的 theme-vars.css 一致。
 * 手机端持久化键：octop_ui / octop:ui-palette。
 */
enum OctopPalette {
  rose('rose', '玫瑰'),
  tech('tech', '科技蓝'),
  indigo('indigo', '靛蓝'),
  teal('teal', '青绿'),
  violet('violet', '紫罗兰'),
  emerald('emerald', '翡翠'),
  amber('amber', '琥珀'),
  slate('slate', '石墨');

  const OctopPalette(this.key, this.labelZh);

  final String key;
  final String labelZh;

  static const OctopPalette defaultPalette = OctopPalette.rose;

  static OctopPalette fromKey(String? key) =>
      values.firstWhere((p) => p.key == key, orElse: () => defaultPalette);
}

enum OctopThemeMode {
  system('system', '跟随系统'),
  light('light', '浅色'),
  dark('dark', '深色');

  const OctopThemeMode(this.key, this.labelZh);

  final String key;
  final String labelZh;

  static OctopThemeMode fromKey(String? key) =>
      values.firstWhere((m) => m.key == key, orElse: () => OctopThemeMode.system);
}

Color _rgb(int value) => Color(0xFF000000 | value);
Color _alpha(int value, double alpha) => _rgb(value).withValues(alpha: alpha);

class _Tint {
  const _Tint({
    required this.brand,
    required this.brandHover,
    required this.brandActive,
    required this.textBrand,
    required this.brandBg,
    required this.brandLight,
    required this.brandBorder,
    required this.bubbleBg,
    required this.bubbleBorder,
    required this.hover,
    required this.active,
    required this.selected,
    required this.sidebarActiveBg,
    required this.sidebarActiveText,
    required this.rowBorder,
  });

  final Color brand;
  final Color brandHover;
  final Color brandActive;
  final Color textBrand;
  final Color brandBg;
  final Color brandLight;
  final Color brandBorder;
  final Color bubbleBg;
  final Color bubbleBorder;
  final Color hover;
  final Color active;
  final Color selected;
  final Color sidebarActiveBg;
  final Color sidebarActiveText;
  final Color rowBorder;
}

class _Neutrals {
  const _Neutrals({
    required this.bgPrimary,
    required this.bgSecondary,
    required this.bgTertiary,
    required this.bgElevated,
    required this.bgLayout,
    required this.bgContainer,
    required this.bgSidebar,
    required this.bgPage,
    required this.bgSubtle,
    required this.bgCode,
    required this.bgToolbar,
    required this.bgGlass,
    required this.surface,
    required this.surfaceSunken,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textQuaternary,
    required this.textPlaceholder,
    required this.textInverse,
    required this.borderPrimary,
    required this.borderSecondary,
    required this.borderInput,
    required this.borderStrong,
    required this.success,
    required this.danger,
    required this.warning,
    required this.warningText,
    required this.info,
    required this.sidebarBorder,
    required this.sidebarItemHover,
    required this.sidebarGroupText,
  });

  final Color bgPrimary;
  final Color bgSecondary;
  final Color bgTertiary;
  final Color bgElevated;
  final Color bgLayout;
  final Color bgContainer;
  final Color bgSidebar;
  final Color bgPage;
  final Color bgSubtle;
  final Color bgCode;
  final Color bgToolbar;
  final Color bgGlass;
  final Color surface;
  final Color surfaceSunken;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textQuaternary;
  final Color textPlaceholder;
  final Color textInverse;
  final Color borderPrimary;
  final Color borderSecondary;
  final Color borderInput;
  final Color borderStrong;
  final Color success;
  final Color danger;
  final Color warning;
  final Color warningText;
  final Color info;
  final Color sidebarBorder;
  final Color sidebarItemHover;
  final Color sidebarGroupText;
}

const _lightNeutrals = _Neutrals(
  bgPrimary: Color(0xFFFFFFFF),
  bgSecondary: Color(0xFFF7F8FA),
  bgTertiary: Color(0xFFF0F1F3),
  bgElevated: Color(0xFFFFFFFF),
  bgLayout: Color(0xFFF5F6F8),
  bgContainer: Color(0xFFFFFFFF),
  bgSidebar: Color(0xFFFFFFFF),
  bgPage: Color(0xFFF5F6F8),
  bgSubtle: Color(0xFFF3F4F6),
  bgCode: Color(0xFFF5F6F8),
  bgToolbar: Color(0xFFFAFBFC),
  bgGlass: Color(0xCCFFFFFF),
  surface: Color(0xFFFFFFFF),
  surfaceSunken: Color(0xFFF7F8FA),
  textPrimary: Color(0xFF111827),
  textSecondary: Color(0xFF4B5563),
  textTertiary: Color(0xFF9CA3AF),
  textQuaternary: Color(0xFFD1D5DB),
  textPlaceholder: Color(0xFFC0C5CE),
  textInverse: Color(0xFFFFFFFF),
  borderPrimary: Color(0xFFE5E7EB),
  borderSecondary: Color(0xFFF3F4F6),
  borderInput: Color(0xFFD1D5DB),
  borderStrong: Color(0xFFD1D5DB),
  success: Color(0xFF10B981),
  danger: Color(0xFFEF4444),
  warning: Color(0xFFF59E0B),
  warningText: Color(0xFFD97706),
  info: Color(0xFF3B82F6),
  sidebarBorder: Color(0xFFEBEBEB),
  sidebarItemHover: Color(0xFFF5F5F5),
  sidebarGroupText: Color(0xFFB0B5BE),
);

const _darkNeutrals = _Neutrals(
  bgPrimary: Color(0xFF141414),
  bgSecondary: Color(0xFF1A1A1A),
  bgTertiary: Color(0xFF222222),
  bgElevated: Color(0xFF1E1E1E),
  bgLayout: Color(0xFF0E0E0E),
  bgContainer: Color(0xFF141414),
  bgSidebar: Color(0xFF141414),
  bgPage: Color(0xFF0E0E0E),
  bgSubtle: Color(0xFF1E1E1E),
  bgCode: Color(0xFF1E1E1E),
  bgToolbar: Color(0xFF161616),
  bgGlass: Color(0xCC0E0E0E),
  surface: Color(0xFF1E1E1E),
  surfaceSunken: Color(0xFF1A1A1A),
  textPrimary: Color(0xE6FFFFFF),
  textSecondary: Color(0x99FFFFFF),
  textTertiary: Color(0x59FFFFFF),
  textQuaternary: Color(0x33FFFFFF),
  textPlaceholder: Color(0x29FFFFFF),
  textInverse: Color(0xFF0E0E0E),
  borderPrimary: Color(0x14FFFFFF),
  borderSecondary: Color(0x0DFFFFFF),
  borderInput: Color(0x1FFFFFFF),
  borderStrong: Color(0x29FFFFFF),
  success: Color(0xFF34D399),
  danger: Color(0xFFF87171),
  warning: Color(0xFFFBBF24),
  warningText: Color(0xFFFBBF24),
  info: Color(0xFF60A5FA),
  sidebarBorder: Color(0x0FFFFFFF),
  sidebarItemHover: Color(0x0DFFFFFF),
  sidebarGroupText: Color(0x47FFFFFF),
);

_Tint _tintOf(OctopPalette palette, bool dark) {
  switch (palette) {
    case OctopPalette.rose:
      return dark
          ? _Tint(
              brand: _rgb(0xF08B9A),
              brandHover: _rgb(0xE85D75),
              brandActive: _rgb(0xE85D75),
              textBrand: _rgb(0xF08B9A),
              brandBg: _alpha(0xE85D75, 0.12),
              brandLight: _alpha(0xE85D75, 0.16),
              brandBorder: _alpha(0xE85D75, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0xF08B9A, 0.14),
              hover: _alpha(0xE85D75, 0.08),
              active: _alpha(0xE85D75, 0.14),
              selected: _alpha(0xE85D75, 0.10),
              sidebarActiveBg: _alpha(0xE85D75, 0.14),
              sidebarActiveText: _rgb(0xF08B9A),
              rowBorder: _rgb(0xF08B9A),
            )
          : _Tint(
              brand: _rgb(0xE85D75),
              brandHover: _rgb(0xD14A62),
              brandActive: _rgb(0xB83A50),
              textBrand: _rgb(0xE85D75),
              brandBg: _alpha(0xE85D75, 0.06),
              brandLight: _rgb(0xFDE8EC),
              brandBorder: _alpha(0xE85D75, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0xE85D75, 0.12),
              hover: _alpha(0xE85D75, 0.04),
              active: _alpha(0xE85D75, 0.08),
              selected: _alpha(0xE85D75, 0.06),
              sidebarActiveBg: _rgb(0xFDE8EC),
              sidebarActiveText: _rgb(0xE85D75),
              rowBorder: _rgb(0xE85D75),
            );
    case OctopPalette.tech:
      return dark
          ? _Tint(
              brand: _rgb(0x3A5FE0),
              brandHover: _rgb(0x2E4FD4),
              brandActive: _rgb(0x233FB8),
              textBrand: _rgb(0x7B9BFC),
              brandBg: _alpha(0x4B74FA, 0.14),
              brandLight: _alpha(0x4B74FA, 0.18),
              brandBorder: _alpha(0x3A5FE0, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0x7B9BFC, 0.16),
              hover: _alpha(0x4B74FA, 0.10),
              active: _alpha(0x4B74FA, 0.16),
              selected: _alpha(0x4B74FA, 0.12),
              sidebarActiveBg: _alpha(0x4B74FA, 0.16),
              sidebarActiveText: _rgb(0x7B9BFC),
              rowBorder: _rgb(0x7B9BFC),
            )
          : _Tint(
              brand: _rgb(0x3A5FE0),
              brandHover: _rgb(0x2E4FD4),
              brandActive: _rgb(0x233FB8),
              textBrand: _rgb(0x3A5FE0),
              brandBg: _alpha(0x4B74FA, 0.06),
              brandLight: _rgb(0xF1F4FF),
              brandBorder: _alpha(0x3A5FE0, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0x4B74FA, 0.12),
              hover: _alpha(0x4B74FA, 0.04),
              active: _alpha(0x4B74FA, 0.08),
              selected: _alpha(0x4B74FA, 0.06),
              sidebarActiveBg: _rgb(0xF1F4FF),
              sidebarActiveText: _rgb(0x4B74FA),
              rowBorder: _rgb(0x4B74FA),
            );
    case OctopPalette.indigo:
      return dark
          ? _Tint(
              brand: _rgb(0x4F46E5),
              brandHover: _rgb(0x4338CA),
              brandActive: _rgb(0x3730A3),
              textBrand: _rgb(0x818CF8),
              brandBg: _alpha(0x6366F1, 0.14),
              brandLight: _alpha(0x6366F1, 0.18),
              brandBorder: _alpha(0x4F46E5, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0x818CF8, 0.16),
              hover: _alpha(0x6366F1, 0.10),
              active: _alpha(0x6366F1, 0.16),
              selected: _alpha(0x6366F1, 0.12),
              sidebarActiveBg: _alpha(0x6366F1, 0.16),
              sidebarActiveText: _rgb(0x818CF8),
              rowBorder: _rgb(0x818CF8),
            )
          : _Tint(
              brand: _rgb(0x4F46E5),
              brandHover: _rgb(0x4338CA),
              brandActive: _rgb(0x3730A3),
              textBrand: _rgb(0x4F46E5),
              brandBg: _alpha(0x6366F1, 0.06),
              brandLight: _rgb(0xEEF2FF),
              brandBorder: _alpha(0x4F46E5, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0x6366F1, 0.12),
              hover: _alpha(0x6366F1, 0.04),
              active: _alpha(0x6366F1, 0.08),
              selected: _alpha(0x6366F1, 0.06),
              sidebarActiveBg: _rgb(0xEEF2FF),
              sidebarActiveText: _rgb(0x6366F1),
              rowBorder: _rgb(0x6366F1),
            );
    case OctopPalette.teal:
      return dark
          ? _Tint(
              brand: _rgb(0x0F766E),
              brandHover: _rgb(0x115E59),
              brandActive: _rgb(0x134E4A),
              textBrand: _rgb(0x2DD4BF),
              brandBg: _alpha(0x0D9488, 0.14),
              brandLight: _alpha(0x0D9488, 0.18),
              brandBorder: _alpha(0x0F766E, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0x2DD4BF, 0.16),
              hover: _alpha(0x0D9488, 0.10),
              active: _alpha(0x0D9488, 0.16),
              selected: _alpha(0x0D9488, 0.12),
              sidebarActiveBg: _alpha(0x0D9488, 0.16),
              sidebarActiveText: _rgb(0x2DD4BF),
              rowBorder: _rgb(0x2DD4BF),
            )
          : _Tint(
              brand: _rgb(0x0F766E),
              brandHover: _rgb(0x115E59),
              brandActive: _rgb(0x134E4A),
              textBrand: _rgb(0x0F766E),
              brandBg: _alpha(0x0D9488, 0.06),
              brandLight: _rgb(0xF0FDFA),
              brandBorder: _alpha(0x0F766E, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0x0D9488, 0.12),
              hover: _alpha(0x0D9488, 0.04),
              active: _alpha(0x0D9488, 0.08),
              selected: _alpha(0x0D9488, 0.06),
              sidebarActiveBg: _rgb(0xF0FDFA),
              sidebarActiveText: _rgb(0x0D9488),
              rowBorder: _rgb(0x0D9488),
            );
    case OctopPalette.violet:
      return dark
          ? _Tint(
              brand: _rgb(0x7C3AED),
              brandHover: _rgb(0x6D28D9),
              brandActive: _rgb(0x5B21B6),
              textBrand: _rgb(0xA78BFA),
              brandBg: _alpha(0x7C3AED, 0.14),
              brandLight: _alpha(0x7C3AED, 0.18),
              brandBorder: _alpha(0x7C3AED, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0xA78BFA, 0.16),
              hover: _alpha(0x7C3AED, 0.10),
              active: _alpha(0x7C3AED, 0.16),
              selected: _alpha(0x7C3AED, 0.12),
              sidebarActiveBg: _alpha(0x7C3AED, 0.16),
              sidebarActiveText: _rgb(0xA78BFA),
              rowBorder: _rgb(0xA78BFA),
            )
          : _Tint(
              brand: _rgb(0x7C3AED),
              brandHover: _rgb(0x6D28D9),
              brandActive: _rgb(0x5B21B6),
              textBrand: _rgb(0x7C3AED),
              brandBg: _alpha(0x7C3AED, 0.06),
              brandLight: _rgb(0xF5F3FF),
              brandBorder: _alpha(0x7C3AED, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0x7C3AED, 0.12),
              hover: _alpha(0x7C3AED, 0.04),
              active: _alpha(0x7C3AED, 0.08),
              selected: _alpha(0x7C3AED, 0.06),
              sidebarActiveBg: _rgb(0xF5F3FF),
              sidebarActiveText: _rgb(0x7C3AED),
              rowBorder: _rgb(0x7C3AED),
            );
    case OctopPalette.emerald:
      return dark
          ? _Tint(
              brand: _rgb(0x047857),
              brandHover: _rgb(0x065F46),
              brandActive: _rgb(0x064E3B),
              textBrand: _rgb(0x34D399),
              brandBg: _alpha(0x10B981, 0.14),
              brandLight: _alpha(0x10B981, 0.18),
              brandBorder: _alpha(0x047857, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0x34D399, 0.16),
              hover: _alpha(0x10B981, 0.10),
              active: _alpha(0x10B981, 0.16),
              selected: _alpha(0x10B981, 0.12),
              sidebarActiveBg: _alpha(0x10B981, 0.16),
              sidebarActiveText: _rgb(0x34D399),
              rowBorder: _rgb(0x34D399),
            )
          : _Tint(
              brand: _rgb(0x047857),
              brandHover: _rgb(0x065F46),
              brandActive: _rgb(0x064E3B),
              textBrand: _rgb(0x047857),
              brandBg: _alpha(0x10B981, 0.06),
              brandLight: _rgb(0xECFDF5),
              brandBorder: _alpha(0x047857, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0x10B981, 0.12),
              hover: _alpha(0x10B981, 0.04),
              active: _alpha(0x10B981, 0.08),
              selected: _alpha(0x10B981, 0.06),
              sidebarActiveBg: _rgb(0xECFDF5),
              sidebarActiveText: _rgb(0x10B981),
              rowBorder: _rgb(0x10B981),
            );
    case OctopPalette.amber:
      return dark
          ? _Tint(
              brand: _rgb(0xB45309),
              brandHover: _rgb(0x92400E),
              brandActive: _rgb(0x78350F),
              textBrand: _rgb(0xFBBF24),
              brandBg: _alpha(0xF59E0B, 0.14),
              brandLight: _alpha(0xF59E0B, 0.18),
              brandBorder: _alpha(0xB45309, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0xFBBF24, 0.16),
              hover: _alpha(0xF59E0B, 0.10),
              active: _alpha(0xF59E0B, 0.16),
              selected: _alpha(0xF59E0B, 0.12),
              sidebarActiveBg: _alpha(0xF59E0B, 0.16),
              sidebarActiveText: _rgb(0xFBBF24),
              rowBorder: _rgb(0xFBBF24),
            )
          : _Tint(
              brand: _rgb(0xB45309),
              brandHover: _rgb(0x92400E),
              brandActive: _rgb(0x78350F),
              textBrand: _rgb(0xB45309),
              brandBg: _alpha(0xF59E0B, 0.06),
              brandLight: _rgb(0xFFFFFBEB),
              brandBorder: _alpha(0xB45309, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0xF59E0B, 0.14),
              hover: _alpha(0xF59E0B, 0.04),
              active: _alpha(0xF59E0B, 0.08),
              selected: _alpha(0xF59E0B, 0.06),
              sidebarActiveBg: _rgb(0xFFFFFBEB),
              sidebarActiveText: _rgb(0xB45309),
              rowBorder: _rgb(0xB45309),
            );
    case OctopPalette.slate:
      return dark
          ? _Tint(
              brand: _rgb(0x475569),
              brandHover: _rgb(0x334155),
              brandActive: _rgb(0x1E293B),
              textBrand: _rgb(0x94A3B8),
              brandBg: _alpha(0x94A3B8, 0.14),
              brandLight: _alpha(0x94A3B8, 0.18),
              brandBorder: _alpha(0x475569, 0.35),
              bubbleBg: _alpha(0xFFFFFF, 0.06),
              bubbleBorder: _alpha(0x94A3B8, 0.16),
              hover: _alpha(0x94A3B8, 0.10),
              active: _alpha(0x94A3B8, 0.16),
              selected: _alpha(0x94A3B8, 0.12),
              sidebarActiveBg: _alpha(0x94A3B8, 0.16),
              sidebarActiveText: _rgb(0x94A3B8),
              rowBorder: _rgb(0x94A3B8),
            )
          : _Tint(
              brand: _rgb(0x475569),
              brandHover: _rgb(0x334155),
              brandActive: _rgb(0x1E293B),
              textBrand: _rgb(0x475569),
              brandBg: _alpha(0x64748B, 0.06),
              brandLight: _rgb(0xF1F5F9),
              brandBorder: _alpha(0x475569, 0.28),
              bubbleBg: _alpha(0xFFFFFF, 0.45),
              bubbleBorder: _alpha(0x64748B, 0.14),
              hover: _alpha(0x64748B, 0.05),
              active: _alpha(0x64748B, 0.09),
              selected: _alpha(0x64748B, 0.07),
              sidebarActiveBg: _rgb(0xF1F5F9),
              sidebarActiveText: _rgb(0x475569),
              rowBorder: _rgb(0x475569),
            );
  }
}

@immutable
class OctopColors extends ThemeExtension<OctopColors> {
  const OctopColors({
    required this.bgPrimary,
    required this.bgSecondary,
    required this.bgTertiary,
    required this.bgElevated,
    required this.bgLayout,
    required this.bgContainer,
    required this.bgSidebar,
    required this.bgPage,
    required this.bgSubtle,
    required this.bgCode,
    required this.bgToolbar,
    required this.bgGlass,
    required this.bgHover,
    required this.bgActive,
    required this.bgSelected,
    required this.surface,
    required this.surfaceSunken,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textQuaternary,
    required this.textPlaceholder,
    required this.textInverse,
    required this.borderPrimary,
    required this.borderSecondary,
    required this.borderInput,
    required this.borderStrong,
    required this.borderFocus,
    required this.brand,
    required this.brandHover,
    required this.brandActive,
    required this.brandSoft,
    required this.brandLight,
    required this.brandBg,
    required this.brandBorder,
    required this.textBrand,
    required this.onBrand,
    required this.assistantBubbleBg,
    required this.assistantBubbleBorder,
    required this.success,
    required this.danger,
    required this.warning,
    required this.warningText,
    required this.info,
    required this.sidebarBorder,
    required this.sidebarItemHover,
    required this.sidebarItemActiveBg,
    required this.sidebarItemActiveText,
    required this.sidebarGroupText,
    required this.rowSelectedBg,
    required this.rowSelectedBorder,
    required this.isDark,
  });

  final Color bgPrimary;
  final Color bgSecondary;
  final Color bgTertiary;
  final Color bgElevated;
  final Color bgLayout;
  final Color bgContainer;
  final Color bgSidebar;
  final Color bgPage;
  final Color bgSubtle;
  final Color bgCode;
  final Color bgToolbar;
  final Color bgGlass;
  final Color bgHover;
  final Color bgActive;
  final Color bgSelected;
  final Color surface;
  final Color surfaceSunken;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textQuaternary;
  final Color textPlaceholder;
  final Color textInverse;
  final Color borderPrimary;
  final Color borderSecondary;
  final Color borderInput;
  final Color borderStrong;
  final Color borderFocus;
  final Color brand;
  final Color brandHover;
  final Color brandActive;
  final Color brandSoft;
  final Color brandLight;
  final Color brandBg;
  final Color brandBorder;
  final Color textBrand;
  final Color onBrand;
  final Color assistantBubbleBg;
  final Color assistantBubbleBorder;
  final Color success;
  final Color danger;
  final Color warning;
  final Color warningText;
  final Color info;
  final Color sidebarBorder;
  final Color sidebarItemHover;
  final Color sidebarItemActiveBg;
  final Color sidebarItemActiveText;
  final Color sidebarGroupText;
  final Color rowSelectedBg;
  final Color rowSelectedBorder;
  final bool isDark;

  static OctopColors of(BuildContext context) =>
      Theme.of(context).extension<OctopColors>()!;

  // 主题切换不做颜色插值，直接整体替换。
  @override
  OctopColors copyWith() => this;

  @override
  OctopColors lerp(ThemeExtension<OctopColors>? other, double t) {
    if (other is! OctopColors) return this;
    return t < 0.5 ? this : other;
  }
}

OctopColors octopColors(OctopPalette palette, bool dark) {
  final t = _tintOf(palette, dark);
  final n = dark ? _darkNeutrals : _lightNeutrals;
  return OctopColors(
    bgPrimary: n.bgPrimary,
    bgSecondary: n.bgSecondary,
    bgTertiary: n.bgTertiary,
    bgElevated: n.bgElevated,
    bgLayout: n.bgLayout,
    bgContainer: n.bgContainer,
    bgSidebar: n.bgSidebar,
    bgPage: n.bgPage,
    bgSubtle: n.bgSubtle,
    bgCode: n.bgCode,
    bgToolbar: n.bgToolbar,
    bgGlass: n.bgGlass,
    bgHover: t.hover,
    bgActive: t.active,
    bgSelected: t.selected,
    surface: n.surface,
    surfaceSunken: n.surfaceSunken,
    textPrimary: n.textPrimary,
    textSecondary: n.textSecondary,
    textTertiary: n.textTertiary,
    textQuaternary: n.textQuaternary,
    textPlaceholder: n.textPlaceholder,
    textInverse: n.textInverse,
    borderPrimary: n.borderPrimary,
    borderSecondary: n.borderSecondary,
    borderInput: n.borderInput,
    borderStrong: n.borderStrong,
    borderFocus: t.textBrand,
    brand: t.brand,
    brandHover: t.brandHover,
    brandActive: t.brandActive,
    brandSoft: t.active,
    brandLight: t.brandLight,
    brandBg: t.brandBg,
    brandBorder: t.brandBorder,
    textBrand: t.textBrand,
    onBrand: const Color(0xFFFFFFFF),
    assistantBubbleBg: t.bubbleBg,
    assistantBubbleBorder: t.bubbleBorder,
    success: n.success,
    danger: n.danger,
    warning: n.warning,
    warningText: n.warningText,
    info: n.info,
    sidebarBorder: n.sidebarBorder,
    sidebarItemHover: n.sidebarItemHover,
    sidebarItemActiveBg: t.sidebarActiveBg,
    sidebarItemActiveText: t.sidebarActiveText,
    sidebarGroupText: n.sidebarGroupText,
    rowSelectedBg: t.selected,
    rowSelectedBorder: t.rowBorder,
    isDark: dark,
  );
}

/* ───────────────────────── 圆角 / 阴影 / 动效 ───────────────────────── */

const double radiusSm = 5;
const double radiusMd = 8;
const double radiusLg = 12;
const double radiusXl = 18;
const double radiusFull = 9999;
const double cardRadius = 12;

const int durationFast = 120;
const int durationBase = 180;
const int durationSlow = 280;
const int durationSpring = 320;

const Curve octopSpringEasing = Cubic(0.34, 1.56, 0.64, 1);

Color octopShadowColor(bool dark) =>
    dark ? const Color(0x66000000) : const Color(0x14000000);

double octopShadowBlur(double base, bool dark) => dark ? base * 1.5 : base;

List<BoxShadow> octopShadow({
  required bool dark,
  double blur = 2,
  double dy = 1,
  double spread = 0,
}) =>
    [
      BoxShadow(
        color: octopShadowColor(dark),
        blurRadius: octopShadowBlur(blur, dark),
        offset: Offset(0, dy),
        spreadRadius: spread,
      ),
    ];
