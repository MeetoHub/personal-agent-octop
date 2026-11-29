import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'icons/octop_icons.dart';

typedef AvatarImageLoader = Future<Uint8List?> Function(String url);

/// 专家头像：图片 > Lucide 矢量 > layers 兜底，顺序与本体一致。
class ExpertAvatar extends StatefulWidget {
  const ExpertAvatar({
    super.key,
    this.iconUrl,
    this.iconName,
    required this.accent,
    this.slot = 42,
    this.imageLoader,
  });

  final String? iconUrl;
  final String? iconName;
  final Color accent;
  final double slot;
  final AvatarImageLoader? imageLoader;

  /// 换头像 / 恢复默认后调用，避免列表和详情继续拿旧图。
  static void clearCache() => _ExpertAvatarState.clearCache();

  @override
  State<ExpertAvatar> createState() => _ExpertAvatarState();
}

class _ExpertAvatarState extends State<ExpertAvatar> {
  static final Map<String, Future<_AvatarData?>> _cache = {};

  /// 换头像 / 恢复默认后必须清掉，否则列表和详情一直拿旧图。
  static void clearCache() => _cache.clear();

  _AvatarData? _data;
  bool _failed = false;

  String? get _url {
    final raw = widget.iconUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    // 后端内置头像是 SVG，云端准备了同名 PNG
    return raw.endsWith('.svg') ? '${raw.substring(0, raw.length - 4)}.png' : raw;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ExpertAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.iconUrl != widget.iconUrl) {
      _data = null;
      _failed = false;
      _load();
    }
  }

  void _load() {
    final url = _url;
    final loader = widget.imageLoader;
    if (url == null || loader == null) return;
    final future = _cache.putIfAbsent(url, () async {
      final bytes = await loader(url);
      if (bytes == null) return null;
      final transparent = await _hasTransparency(bytes);
      return _AvatarData(bytes, transparent);
    });
    future.then((value) {
      if (!mounted) return;
      if (value == null) {
        setState(() => _failed = true);
      } else {
        setState(() => _data = value);
      }
    });
  }

  static Future<bool> _hasTransparency(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      frame.image.dispose();
      codec.dispose();
      if (data == null) return false;
      for (var i = 3; i < data.lengthInBytes; i += 4) {
        if (data.getUint8(i) < 250) return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final slot = widget.slot;
    final radius = BorderRadius.circular(slot * 0.22);
    final data = _data;
    if (data != null) {
      if (data.transparent) {
        return SizedBox(
          width: slot,
          height: slot,
          child: Image.memory(
            data.bytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _fallback(slot, radius),
          ),
        );
      }
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          width: slot,
          height: slot,
          child: Image.memory(
            data.bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _fallback(slot, radius),
          ),
        ),
      );
    }

    // 下载中先画占位，失败才落回矢量，避免图标闪一下再被图片替换
    if (_url != null && !_failed) {
      return Container(
        width: slot,
        height: slot,
        decoration: BoxDecoration(
          color: widget.accent.withValues(alpha: 0.102),
          borderRadius: radius,
        ),
      );
    }

    return _fallback(slot, radius);
  }

  Widget _fallback(double slot, BorderRadius radius) {
    return Container(
      width: slot,
      height: slot,
      decoration: BoxDecoration(
        color: widget.accent.withValues(alpha: 0.102),
        borderRadius: radius,
      ),
      child: Center(
        child: OctopIcon(
          widget.iconName ?? 'layers',
          size: slot * 0.524,
          color: widget.accent,
        ),
      ),
    );
  }
}

class _AvatarData {
  const _AvatarData(this.bytes, this.transparent);

  final Uint8List bytes;
  final bool transparent;
}
