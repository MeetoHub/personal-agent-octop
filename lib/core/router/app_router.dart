import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/hub_api.dart';
import '../../core/api/octop_api.dart';
import '../../core/api/octop_client.dart';

import '../../features/brief/brief_screen.dart';
import '../../features/browser/browser_overlay.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/experts/expert_detail_screen.dart';
import '../../features/experts/experts_screen.dart';
import '../../features/health/health_screen.dart';
import '../../features/knowledge/knowledge_folder_screen.dart';
import '../../features/memory/memory_screen.dart';
import '../../features/placeholder/placeholder_screen.dart';
import '../../features/settings/app_settings_screen.dart';
import '../../features/settings/health_data_screen.dart';
import '../../features/settings/json_settings_screen.dart';
import '../../features/settings/models_screen.dart';
import '../../features/settings/phone_control_screen.dart';
import '../../features/settings/plugins_screen.dart';
import '../../features/settings/skills_screen.dart';
import '../../features/settings/worker_template_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/tasks/agenda_screen.dart';
import '../../features/tickets/ticket_detail_screen.dart';
import '../../features/tasks/schedule_screen.dart';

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
              pageBuilder: (context, state) =>
                  _fadePage(state, const ChatScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/tasks',
              pageBuilder: (context, state) =>
                  _fadePage(state, const AgendaScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/memory',
              pageBuilder: (context, state) =>
                  _fadePage(state, const MemoryScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/health',
              pageBuilder: (context, state) =>
                  _fadePage(state, const HealthScreen()),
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
      path: '/settings/app',
      pageBuilder: (context, state) =>
          _fadePage(state, const AppSettingsScreen()),
    ),

    GoRoute(
      path: '/settings/connectors',
      pageBuilder: (context, state) => _fadePage(
        state,
        SettingsJsonScreen(
          title: '连接器',
          subtitle: '外部服务接入',
          asList: true,
          emptyText: '还没有已连接的实例。',
          note: '新增连接要授权外部账号，请在网页端完成。',
          loader: (api, hub) => api.listInstances(),
        ),
      ),
    ),
    GoRoute(
      path: '/settings/usage',
      pageBuilder: (context, state) => _fadePage(
        state,
        SettingsJsonScreen(
          title: 'Token 统计',
          subtitle: '它花了多少',
          emptyText: '还没有用量数据。',
          loader: (api, hub) => hub.usageSummary(),
        ),
      ),
    ),
    GoRoute(
      path: '/settings/users',
      pageBuilder: (context, state) => _fadePage(
        state,
        const SettingsJsonScreen(
          title: '用户管理',
          subtitle: '谁能用这个本体',
          emptyText: '没有用户数据。',
          loader: _loadUsers,
        ),
      ),
    ),
    GoRoute(
      path: '/settings/storage',
      pageBuilder: (context, state) => _fadePage(
        state,
        const SettingsJsonScreen(
          title: '存储管理',
          subtitle: '文件存在哪',
          loader: _loadStorage,
        ),
      ),
    ),
    GoRoute(
      path: '/settings/security',
      pageBuilder: (context, state) => _fadePage(
        state,
        const SettingsJsonScreen(
          title: '安全防护',
          subtitle: '它被允许做什么',
          loader: _loadSecurity,
        ),
      ),
    ),
    GoRoute(
      path: '/settings/cloud',
      pageBuilder: (context, state) => _fadePage(
        state,
        const SettingsJsonScreen(
          title: '云端协同',
          subtitle: '腾讯云主机概况',
          loader: _loadCloud,
        ),
      ),
    ),
    GoRoute(
      path: '/settings/models',
      pageBuilder: (context, state) => _fadePage(state, const ModelsScreen()),
    ),
    GoRoute(
      path: '/settings/plugins',
      pageBuilder: (context, state) => _fadePage(state, const PluginsScreen()),
    ),
    GoRoute(
      path: '/settings/worker-templates',
      pageBuilder: (context, state) =>
          _fadePage(state, const WorkerTemplateScreen()),
    ),
    GoRoute(
      path: '/settings/skills',
      pageBuilder: (context, state) => _fadePage(state, const SkillsScreen()),
    ),
    GoRoute(
      path: '/settings/phone',
      pageBuilder: (context, state) =>
          _fadePage(state, const PhoneControlScreen()),
    ),
    GoRoute(
      path: '/settings/health',
      pageBuilder: (context, state) =>
          _fadePage(state, const HealthDataScreen()),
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
          _fadePage(state, const ExpertsScreen()),
    ),
    GoRoute(
      path: '/expert/:id',
      pageBuilder: (context, state) => _fadePage(
        state,
        ExpertDetailScreen(agentId: state.pathParameters['id'] ?? ''),
      ),
    ),
    GoRoute(
      path: '/schedule',
      pageBuilder: (context, state) =>
          _fadePage(state, const ScheduleScreen()),
    ),
    GoRoute(
      path: '/ticket/:id',
      pageBuilder: (context, state) => _fadePage(
        state,
        TicketDetailScreen(ticketId: state.pathParameters['id'] ?? ''),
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
        KnowledgeFolderScreen(kbId: state.pathParameters['kbId'] ?? ''),
      ),
    ),
    GoRoute(
      path: '/brief',
      pageBuilder: (context, state) =>
          _fadePage(state, const BriefScreen()),
    ),
    GoRoute(
      path: '/browser',
      pageBuilder: (context, state) =>
          _fadePage(state, const BrowserScreen()),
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

Future<OctopResponse> _loadUsers(OctopApi api, HubApi hub) => hub.users();
Future<OctopResponse> _loadStorage(OctopApi api, HubApi hub) =>
    hub.adminStorageBackends();
Future<OctopResponse> _loadSecurity(OctopApi api, HubApi hub) =>
    hub.securityPolicy();
Future<OctopResponse> _loadCloud(OctopApi api, HubApi hub) =>
    hub.cloudStatus();
