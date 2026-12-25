import 'screens/daily_min.dart';
import 'screens/sport_screen.dart';
import 'screens/solve_screen.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'cloud/cloud.dart';
import 'screens/auth_screen.dart';
import 'screens/coach.dart';
import 'screens/exams.dart';
import 'screens/onboarding.dart';
import 'screens/plan.dart';
import 'screens/tablet_shell.dart';
import 'screens/lock_screen.dart' show AlarmWatcher;
import 'screens/today.dart';
import 'screens/topics.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  runApp(CakirApp(state: state));
  state.load().then((_) => cloud.init(state));
}

class CakirApp extends StatelessWidget {
  const CakirApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: cloud,
        builder: (context, _) {
          final s = AppScope.of(context);
          final mode = switch (s.settings.themeMode) {
            1 => ThemeMode.light,
            2 => ThemeMode.system,
            _ => ThemeMode.dark,
          };
          return MaterialApp(
            title: 'ÇAKIR',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light, s.settings.colorScheme),
            darkTheme: buildTheme(Brightness.dark, s.settings.colorScheme),
            themeMode: mode,
            locale: const Locale('tr', 'TR'),
            supportedLocales: const [Locale('tr', 'TR')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: !s.ready
                ? const _Splash()
                : cloud.initialized && !cloud.signedIn
                ? const AuthScreen()
                : cloud.blocked
                ? const BlockedScreen()
                : (!s.settings.onboarded
                      ? (cloud.signedIn && !cloud.firstSyncDone ? const _Splash() : const OnboardingScreen())
                      : s.deviceMode == null
                      ? const DeviceModeScreen()
                      : const HomeShell()),
          );
        },
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: Center(
        child: Text(
          'ÇAKIR',
          style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 6, color: p.accent),
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_HomeShellState>()?.go(tab);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  void go(int i) => setState(() => index = i);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybeShowDailyMin(context);
    });
  }

  static const _tabs = [TodayScreen(), TopicsScreen(), PlanScreen(), ExamsScreen(), SolveScreen(), SportScreen(), CoachScreen()];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (s.deviceMode == 'tablet') {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: AlarmWatcher(
          child: TabletShell(index: index, onSelect: go, children: _tabs),
        ),
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: AlarmWatcher(
        child: Scaffold(
          body: IndexedStack(index: index, children: _tabs),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.border)),
            ),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) {
                HapticFeedback.selectionClick();
                go(i);
              },
              destinations: [
                for (final t in shellTabs) NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.phoneLabel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
