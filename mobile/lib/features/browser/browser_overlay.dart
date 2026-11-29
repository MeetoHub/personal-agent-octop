import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../core/ws/browser_stream.dart';
import '../../state/browser_controller.dart';
import '../../widgets/glass.dart';

/// 三态比例，与原生 BrowserOverlay.kt 的 PIP_FRAC / HALF_FRAC 对齐。
const double _pipFrac = 0.24;
const double _halfFrac = 0.56;

/// 浏览器三态：浮窗（PIP）→ 半屏抽屉 → 全屏。
///
/// - 点浮窗 / 上滑浮窗：升到半屏抽屉
/// - 抽屉顶部把手往下拖：回浮窗；往上拖：全屏
/// - 全屏时左边缘右滑：回半屏
/// - 抽屉右上角 ×：只收起抽屉，浏览器和画面保留（与原生一致）
class BrowserOverlay extends ConsumerStatefulWidget {
  const BrowserOverlay({super.key});

  @override
  ConsumerState<BrowserOverlay> createState() => _BrowserOverlayState();
}

class _BrowserOverlayState extends ConsumerState<BrowserOverlay> {
  /// 拖拽中的临时高度比例；null 表示按 stage 吸附。
  double? _dragFrac;
  bool _dragging = false;
  double _edgeDrag = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(browserProvider);
    if (!state.visible) return const SizedBox.shrink();
    final c = context.octop;
    final controller = ref.read(browserProvider.notifier);
    final stage = state.stage;
    final statusText = state.error ??
        (state.status.isEmpty ? '等待画面…' : state.status);

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screenH = constraints.maxHeight;
          final target = switch (stage) {
            BrowserStage.pip => _pipFrac,
            BrowserStage.half => _halfFrac,
            BrowserStage.full => 1.0,
          };
          final frac = (_dragFrac ?? target).clamp(_pipFrac, 1.0);
          final progress =
              ((frac - _pipFrac) / (_halfFrac - _pipFrac)).clamp(0.0, 1.0);
          final fullT = ((frac - _halfFrac) / (1 - _halfFrac)).clamp(0.0, 1.0);
          final corner = 26.0 * (1 - fullT);
          final duration =
              _dragging ? Duration.zero : const Duration(milliseconds: 260);

          return Stack(
            children: [
              if (stage != BrowserStage.pip) ...[
                // 轻点遮罩：收起抽屉，回到浮窗。
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: controller.collapse,
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.30 * progress),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    height: screenH * frac,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: c.bgPage,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(corner),
                      ),
                      border: Border.all(
                        color: c.borderSecondary.withValues(alpha: 0.5),
                      ),
                    ),
                    child: SafeArea(
                      top: true,
                      bottom: false,
                      child: Column(
                        children: [
                          // 把手 + 状态行：整块可上下拖。
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) =>
                                setState(() => _dragging = true),
                            onVerticalDragUpdate: (details) {
                              setState(() {
                                _dragFrac = ((_dragFrac ?? target) -
                                        details.delta.dy / screenH)
                                    .clamp(_pipFrac, 1.0);
                              });
                            },
                            onVerticalDragEnd: (_) => _settle(frac),
                            onVerticalDragCancel: () => _settle(frac),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 10,
                                    bottom: 8,
                                  ),
                                  child: Container(
                                    width: 38,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: c.borderSecondary,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 16,
                                    right: 8,
                                    bottom: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: state.error != null
                                              ? c.danger
                                              : c.brand,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          statusText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Pressable(
                                        onTap: stage == BrowserStage.full
                                            ? controller.expand
                                            : controller.expandFull,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            stage == BrowserStage.full
                                                ? '半屏'
                                                : '全屏',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: c.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Pressable(
                                        onTap: controller.collapse,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            '×',
                                            style: TextStyle(
                                              fontSize: 17,
                                              color: c.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _buildTabStrip(c, state.tabs, controller),
                          Expanded(
                            child: ColoredBox(
                              color: Colors.black,
                              child: state.frame == null
                                  ? Center(
                                      child: Text(
                                        '等待画面…',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    )
                                  : Image.memory(
                                      state.frame!,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      filterQuality: FilterQuality.low,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // 全屏时左边缘右滑 → 半屏。
                if (stage == BrowserStage.full)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 28,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (_) => _edgeDrag = 0,
                      onHorizontalDragUpdate: (details) {
                        _edgeDrag += details.delta.dx;
                        if (_edgeDrag > 90) {
                          _edgeDrag = 0;
                          controller.expand();
                        }
                      },
                      onHorizontalDragEnd: (_) => _edgeDrag = 0,
                      onHorizontalDragCancel: () => _edgeDrag = 0,
                    ),
                  ),
              ],
              if (stage == BrowserStage.pip)
                _buildPipCard(c, controller, statusText, state),
            ],
          );
        },
      ),
    );
  }

  void _settle(double fallback) {
    final controller = ref.read(browserProvider.notifier);
    final value = _dragFrac ?? fallback;
    setState(() {
      _dragging = false;
      _dragFrac = null;
    });
    if (value < (_pipFrac + _halfFrac) / 2) {
      controller.collapse();
    } else if (value > 0.86) {
      controller.expandFull();
    } else {
      controller.expand();
    }
  }

  /// 浮窗卡片：点一下（或上滑）升到半屏，不关闭浏览器。
  Widget _buildPipCard(
    OctopColors c,
    BrowserController controller,
    String statusText,
    BrowserState state,
  ) {
    return Positioned(
      right: 12,
      bottom: 104,
      width: (MediaQuery.sizeOf(context).width * 0.42).clamp(160.0, 240.0),
      child: GestureDetector(
        onTap: controller.expand,
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < -50) controller.expand();
        },
        child: Container(
          decoration: BoxDecoration(
            color: c.bgElevated,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.borderPrimary),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: state.error != null ? c.danger : c.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.open_in_full,
                      size: 13,
                      color: c.textTertiary,
                    ),
                  ],
                ),
              ),
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(16),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: state.frame == null
                      ? ColoredBox(
                          color: Colors.black,
                          child: Center(
                            child: Text(
                              '等待画面…',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        )
                      : Image.memory(
                          state.frame!,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.low,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 标签条：始终显示；活动标签带 ×，末尾是 + 新标签。
  Widget _buildTabStrip(
    OctopColors c,
    List<BrowserTab> tabs,
    BrowserController controller,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Row(
        children: [
          for (final tab in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Pressable(
                onTap: tab.active ? null : () => controller.switchTab(tab.id),
                child: Container(
                  padding: const EdgeInsets.only(
                    left: 10,
                    right: 8,
                    top: 6,
                    bottom: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tab.active
                        ? c.brand.withValues(alpha: 0.16)
                        : c.bgElevated,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Text(
                          _tabLabel(tab),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: tab.active ? c.textPrimary : c.textSecondary,
                          ),
                        ),
                      ),
                      if (tab.active)
                        Pressable(
                          onTap: () => controller.closeTab(tab.id),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Text(
                              '×',
                              style: TextStyle(
                                fontSize: 13,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          Pressable(
            onTap: controller.newTab,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(
                '+',
                style: TextStyle(fontSize: 15, color: c.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 标签标题优先用页面标题，没有就用域名。
String _tabLabel(BrowserTab tab) {
  final title = tab.title.trim();
  if (title.isNotEmpty) return title;
  final host = Uri.tryParse(tab.url)?.host ?? '';
  final clean = host.startsWith('www.') ? host.substring(4) : host;
  return clean.isEmpty ? '新标签页' : clean;
}

/// 浏览器全屏查看：只读画面，不抢聊天输入（对齐原生 BrowserScreen）。
class BrowserScreen extends ConsumerWidget {
  const BrowserScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.octop;
    final state = ref.watch(browserProvider);
    final controller = ref.read(browserProvider.notifier);
    final status = state.status.isEmpty ? '等待画面…' : state.status;
    return ColoredBox(
      color: c.bgPrimary,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              color: c.bgElevated.withValues(alpha: 0.86),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  GlassIconButton(
                    size: 38,
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Icon(
                      Icons.chevron_left,
                      size: 20,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '浏览器操作',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Pressable(
                    scaleDown: 0.94,
                    onTap: () {
                      controller.hide();
                      Navigator.of(context).maybePop();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Text(
                        '关闭',
                        style: TextStyle(
                          fontSize: 12,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.92),
                    child: Center(
                      child: state.frame == null
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  state.error ?? '等待浏览器画面…',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.textSecondary,
                                  ),
                                ),
                                if (state.error != null) ...[
                                  const SizedBox(height: 10),
                                  Pressable(
                                    scaleDown: 0.94,
                                    onTap: controller.retry,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        '重试',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            )
                          : Image.memory(
                              state.frame!,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                              filterQuality: FilterQuality.low,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
