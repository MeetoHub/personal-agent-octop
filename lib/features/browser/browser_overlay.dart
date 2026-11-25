import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/octop_theme.dart';
import '../../state/browser_controller.dart';
import '../../widgets/glass.dart';

class BrowserOverlay extends ConsumerWidget {
  const BrowserOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(browserProvider);
    if (!state.visible) return const SizedBox.shrink();
    final c = context.octop;
    final screen = MediaQuery.sizeOf(context);
    final width = screen.width * (state.expanded ? 0.82 : 0.42);
    return Positioned(
      right: 12,
      bottom: 104,
      child: GestureDetector(
        onTap: () => context.push('/browser'),
        child: Container(
          width: width,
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
                        color: state.error != null ? c.danger : c.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        state.url.isEmpty
                            ? (state.status.isEmpty ? '浏览器' : state.status)
                            : state.url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Pressable(
                      onTap: () =>
                          ref.read(browserProvider.notifier).hide(),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: c.textTertiary,
                        ),
                      ),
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
                      ? Container(
                          color: Colors.black,
                          child: Center(
                            child: Text(
                              state.error ?? state.status,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white70,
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
              if (state.tabs.length > 1)
                SizedBox(
                  height: 28,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      for (final tab in state.tabs)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Pressable(
                            onTap: () => ref
                                .read(browserProvider.notifier)
                                .switchTab(tab.id),
                            child: Center(
                              child: Text(
                                tab.title.isEmpty ? '标签页' : tab.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9,
                                  color: tab.active
                                      ? c.brand
                                      : c.textTertiary,
                                ),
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
      ),
    );
  }
}

class BrowserScreen extends ConsumerWidget {
  const BrowserScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.octop;
    final state = ref.watch(browserProvider);
    final controller = ref.read(browserProvider.notifier);
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
              child: Row(
                children: [
                  Pressable(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(
                        child: Icon(
                          Icons.chevron_left,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      state.url.isEmpty ? '浏览器' : state.url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  Pressable(
                    onTap: controller.newTab,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.add, color: Colors.white, size: 20),
                    ),
                  ),
                  Pressable(
                    onTap: controller.retry,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.refresh,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  Pressable(
                    onTap: () {
                      controller.hide();
                      Navigator.of(context).maybePop();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.close, color: c.danger, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: state.frame == null
                  ? Center(
                      child: Text(
                        state.error ?? state.status,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    )
                  : InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 3,
                      child: Center(
                        child: Image.memory(
                          state.frame!,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
            ),
            if (state.tabs.isNotEmpty)
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    for (final tab in state.tabs)
                      Padding(
                        padding: const EdgeInsets.only(right: 8, bottom: 8),
                        child: Pressable(
                          onTap: () => controller.switchTab(tab.id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: tab.active
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  tab.title.isEmpty ? '标签页' : tab.title,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: tab.active
                                        ? Colors.white
                                        : Colors.white60,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Pressable(
                                  onTap: () => controller.closeTab(tab.id),
                                  child: const Icon(
                                    Icons.close,
                                    size: 12,
                                    color: Colors.white54,
                                  ),
                                ),
                              ],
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
    );
  }
}
