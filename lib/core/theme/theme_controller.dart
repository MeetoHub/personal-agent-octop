import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'octop_tokens.dart';

/// 主题状态：明暗偏好 + 品牌配色。
/// 读写沿用旧版的 SharedPreferences 文件 octop_ui，保证覆盖安装后偏好不丢。
class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeController() {
    _systemDark =
        PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    WidgetsBinding.instance.addObserver(this);
  }

  static const _channel = MethodChannel('octop/native');

  OctopThemeMode _mode = OctopThemeMode.system;
  OctopPalette _palette = OctopPalette.defaultPalette;
  bool _systemDark = false;

  OctopThemeMode get mode => _mode;
  OctopPalette get palette => _palette;
  bool get systemDark => _systemDark;

  bool get isDark => switch (_mode) {
        OctopThemeMode.system => _systemDark,
        OctopThemeMode.light => false,
        OctopThemeMode.dark => true,
      };

  OctopColors get colors => octopColors(_palette, isDark);

  Future<void> load() async {
    try {
      final value = await _channel.invokeMapMethod<String, Object?>(
        'themePrefs.get',
      );
      if (value == null) return;
      final mode = OctopThemeMode.fromKey(value['theme'] as String?);
      final palette = OctopPalette.fromKey(value['palette'] as String?);
      if (mode != _mode || palette != _palette) {
        _mode = mode;
        _palette = palette;
        notifyListeners();
      }
    } on MissingPluginException {
      // 单测/桌面壳没有原生通道，保持默认即可
    } catch (e) {
      debugPrint('读取主题偏好失败: $e');
    }
  }

  Future<void> setMode(OctopThemeMode next) async {
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
    await _persist();
  }

  Future<void> setPalette(OctopPalette next) async {
    if (_palette == next) return;
    _palette = next;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      await _channel.invokeMethod<void>('themePrefs.set', {
        'theme': _mode.key,
        'palette': _palette.key,
      });
    } on MissingPluginException {
      // 同上
    } catch (e) {
      debugPrint('保存主题偏好失败: $e');
    }
  }

  @override
  void didChangePlatformBrightness() {
    final dark =
        PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    if (dark == _systemDark) return;
    _systemDark = dark;
    if (_mode == OctopThemeMode.system) notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// 让任意页面拿到当前主题控制器（应用设置里的外观选择器用）。
class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThemeScope>();
    assert(scope != null, 'ThemeScope 不在当前 widget 树里');
    return scope!.notifier!;
  }
}
