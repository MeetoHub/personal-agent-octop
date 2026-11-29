import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/model/models.dart';
import '../../core/platform/haptics.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/app_events.dart';
import '../../state/composer_overlay.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';
import '../browser/browser_overlay.dart';
import '../phone/phone_pip_host.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  @override
  Widget build(BuildContext context) {
    final imeShown = MediaQuery.viewInsetsOf(context).bottom > 0;
    final composerOverlay = ref.watch(composerOverlayProvider);
    final shell = widget.navigationShell;
    ref.listen(appEventsProvider, (previous, next) {
      if (!next.hasShare) return;
      // 分享进来先回对话页，否则内容会落在一个看不见的输入框里
      context.go('/threads');
    });
    final pending = ref.watch(
      workspaceProvider.select(
        (w) => w.threads
            .where((t) => t.status == TaskStatus.waitingApproval)
            .length,
      ),
    );
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (shell.currentIndex != 0) {
          tabHaptic();
          shell.goBranch(0);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            shell,
            if (shell.currentIndex == 0) const PhonePipHost(),
            const BrowserOverlay(),
          ],
        ),
        bottomNavigationBar: imeShown || composerOverlay
            ? const SizedBox.shrink()
            : _BottomBar(
                currentIndex: shell.currentIndex,
                pending: pending,
                onSelect: (index) {
                  if (index == shell.currentIndex) return;
                  tabHaptic();
                  shell.goBranch(index, initialLocation: false);
                },
              ),
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec(this.label, this.glyph, this.route);

  final String label;
  final TabGlyph glyph;
  final String route;
}

const _tabs = [
  _TabSpec('对话', TabGlyph.chat, '/threads'),
  _TabSpec('任务', TabGlyph.tickets, '/tasks'),
  _TabSpec('记忆', TabGlyph.memory, '/memory'),
  _TabSpec('健康', TabGlyph.health, '/health'),
];

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.currentIndex,
    required this.pending,
    required this.onSelect,
  });

  final int currentIndex;
  final int pending;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Glass(
          borderRadius: BorderRadius.circular(30),
          blur: true,
          height: 64,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / _tabs.length;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 260),
                    curve: octopSpringEasing,
                    left: itemWidth * currentIndex + 2,
                    top: 3,
                    bottom: 3,
                    width: itemWidth - 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: c.isDark
                              ? [
                                  Colors.white.withValues(alpha: 0.16),
                                  Colors.white.withValues(alpha: 0.05),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.94),
                                  c.sidebarItemActiveBg.withValues(alpha: 0.58),
                                ],
                        ),
                        border: Border.all(
                          color: c.isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        Expanded(
                          child: _TabItem(
                            spec: _tabs[i],
                            selected: i == currentIndex,
                            pending: i == 0 ? pending : 0,
                            onTap: () => onSelect(i),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.spec,
    required this.selected,
    required this.pending,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final int pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tint = selected ? c.sidebarItemActiveText : c.textSecondary;
    return Pressable(
      scaleDown: 0.90,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: TabIcon(spec.glyph, color: tint, size: 22),
              ),
              if (pending > 0)
                Positioned(
                  right: -7,
                  top: -4,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: c.danger,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            style: TextStyle(
              fontSize: 10,
              height: 1,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: tint.withValues(alpha: selected ? 1 : 0.86),
            ),
            child: Text(spec.label),
          ),
        ],
      ),
    );
  }
}
