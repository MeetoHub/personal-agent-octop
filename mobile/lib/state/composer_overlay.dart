import 'package:flutter_riverpod/legacy.dart';

/// 附件/相册合并面板是否打开。
///
/// 打开时 MainShell 会像键盘弹出一样隐藏底部 tab，避免面板被 tab 高度裁切。
final composerOverlayProvider = StateProvider<bool>((ref) => false);
