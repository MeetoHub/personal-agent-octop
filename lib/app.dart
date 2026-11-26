import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/theme/octop_theme.dart';
import 'core/theme/octop_tokens.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/activation_screen.dart';
import 'state/app_events.dart';
import 'state/notifications_controller.dart';
import 'state/session_controller.dart';
import 'widgets/glass.dart';

class OctopApp extends StatefulWidget {
  const OctopApp({super.key});

  @override
  State<OctopApp> createState() => _OctopAppState();
}

class _OctopAppState extends State<OctopApp> {
  late final ThemeController _theme;

  @override
  void initState() {
    super.initState();
    _theme = ThemeController();
    _theme.load();
  }

  @override
  void dispose() {
    _theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _theme,
      builder: (context, _) {
        final colors = _theme.colors;
        final dark = _theme.isDark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          ),
          child: ThemeScope(
            controller: _theme,
            child: Consumer(
              builder: (context, ref, _) {
              final session = ref.watch(sessionProvider);
              final events = ref.watch(appEventsProvider);
              final theme = buildOctopTheme(colors);
              if (session.status == SessionStatus.loggedIn &&
                  events.ticketId != null) {
                final ticket = events.ticketId!;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  appRouter.push('/ticket/$ticket');
                  ref.read(appEventsProvider.notifier).consumeTicket();
                });
              }
              Widget app;
              switch (session.status) {
                case SessionStatus.checking:
                  app = _plainApp(
                    theme: theme,
                    dark: dark,
                    home: const _Splash(),
                  );
                case SessionStatus.loggedOut:
                  app = _plainApp(
                    theme: theme,
                    dark: dark,
                    home: Scaffold(
                      backgroundColor: Colors.transparent,
                      body: ActivationScreen(
                        initialEndpoint: session.endpoint,
                        busy: session.busy,
                        error: session.error,
                        hint: session.hint,
                        onActivate: (endpoint, code, deviceName) => ref
                            .read(sessionProvider.notifier)
                            .activate(endpoint, code, deviceName),
                      ),
                    ),
                  );
                case SessionStatus.loggedIn:
                  ref.watch(notificationsProvider);
                  app = MaterialApp.router(
                    title: 'Octop',
                    debugShowCheckedModeBanner: false,
                    color: theme.extension<OctopColors>()?.bgPage,
                    theme: theme,
                    darkTheme: theme,
                    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
                    locale: const Locale('zh', 'CN'),
                    supportedLocales: const [Locale('zh', 'CN')],
                    localizationsDelegates: _delegates,
                    routerConfig: appRouter,
                    builder: _background,
                  );
              }
              return app;
              },
            ),
          ),
        );
      },
    );
  }

  MaterialApp _plainApp({
    required ThemeData theme,
    required bool dark,
    required Widget home,
  }) =>
      MaterialApp(
        title: 'Octop',
        debugShowCheckedModeBanner: false,
        color: theme.extension<OctopColors>()?.bgPage,
        theme: theme,
        darkTheme: theme,
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: _delegates,
        home: home,
        builder: _background,
      );

  static const _delegates = [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  static Widget _background(BuildContext context, Widget? child) =>
      AuroraBackground(child: child);
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Text(
          'Octop',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: c.textTertiary,
          ),
        ),
      ),
    );
  }
}
