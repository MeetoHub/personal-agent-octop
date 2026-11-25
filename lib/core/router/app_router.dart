import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../features/placeholder/placeholder_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/main_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/threads',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          MainShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/threads',
              pageBuilder: (context, state) => _fadePage(
                state,
                const PlaceholderScreen(
                  title: '对话',
                  subtitle: '生活管家',
                  showBack: false,
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/tasks',
              pageBuilder: (context, state) => _fadePage(
                state,
                const PlaceholderScreen(
                  title: '任务',
                  subtitle: '日程与工单',
                  showBack: false,
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/memory',
              pageBuilder: (context, state) => _fadePage(
                state,
                const PlaceholderScreen(
                  title: '记忆',
                  subtitle: '关于你与知识库',
                  showBack: false,
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/health',
              pageBuilder: (context, state) => _fadePage(
                state,
                const PlaceholderScreen(
                  title: '健康',
                  subtitle: '步数、睡眠与用机',
                  showBack: false,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/settings',
      pageBuilder: (context, state) =>
          _fadePage(state, const SettingsScreen()),
    ),
    GoRoute(
      path: '/settings/:section',
      pageBuilder: (context, state) => _fadePage(
        state,
        PlaceholderScreen(title: state.pathParameters['section'] ?? '设置'),
      ),
    ),
    GoRoute(
      path: '/experts',
      pageBuilder: (context, state) =>
          _fadePage(state, const PlaceholderScreen(title: '专家')),
    ),
    GoRoute(
      path: '/expert/:id',
      pageBuilder: (context, state) => _fadePage(
        state,
        PlaceholderScreen(title: state.pathParameters['id'] ?? '专家'),
      ),
    ),
    GoRoute(
      path: '/schedule',
      pageBuilder: (context, state) =>
          _fadePage(state, const PlaceholderScreen(title: '定时任务')),
    ),
    GoRoute(
      path: '/ticket/:id',
      pageBuilder: (context, state) => _fadePage(
        state,
        PlaceholderScreen(title: state.pathParameters['id'] ?? '工单'),
      ),
    ),
    GoRoute(
      path: '/task/:id',
      pageBuilder: (context, state) => _fadePage(
        state,
        PlaceholderScreen(title: state.pathParameters['id'] ?? '任务'),
      ),
    ),
    GoRoute(
      path: '/knowledge/:kbId',
      pageBuilder: (context, state) => _fadePage(
        state,
        PlaceholderScreen(title: state.pathParameters['kbId'] ?? '知识库'),
      ),
    ),
    GoRoute(
      path: '/brief',
      pageBuilder: (context, state) =>
          _fadePage(state, const PlaceholderScreen(title: '简报')),
    ),
    GoRoute(
      path: '/browser',
      pageBuilder: (context, state) =>
          _fadePage(state, const PlaceholderScreen(title: '浏览器')),
    ),
  ],
  errorBuilder: (context, state) => const PlaceholderScreen(title: '页面不存在'),
);

CustomTransitionPage<void> _fadePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 160),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final enter = CurvedAnimation(
        parent: animation,
        curve: Curves.fastOutSlowIn,
        reverseCurve: Curves.linearToEaseOut,
      );
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: const Interval(0, 0.85),
          reverseCurve: Curves.linearToEaseOut,
        ),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1).animate(enter),
          child: child,
        ),
      );
    },
  );
}
