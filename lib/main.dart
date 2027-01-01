import 'screens/daily_min.dart';
import 'screens/sport_screen.dart';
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
import 'screens/game_watcher.dart';
import 'screens/today.dart';
import 'screens/topics.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/intro.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Gri kutu yerine ne olduğunu göster: ekran görüntüsüyle hatayı bulabilelim.
  ErrorWidget.builder = (d) => _ErrorPanel(details: d);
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
            builder: (context, child) => IntroGate(child: child ?? const SizedBox.shrink()),
            locale: const Locale('tr', 'TR'),
            supportedLocales: const [Locale('tr', 'TR')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: !s.ready
                ? const _Splash()
                : cloud.recovering && cloud.signedIn
                ? const NewPasswordScreen()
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
    return const Scaffold(body: Center(child: CakirLogo(size: 96)));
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

  /// Sekmeler telefon dikey/yatay düzen arasında geçerken aynı kalır (açık sayfa, kaydırma yeri kaybolmaz).
  final _tabsKey = GlobalKey(debugLabel: 'tabs');

  void go(int i) => setState(() => index = i);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybeShowDailyMin(context);
    });
  }

  static const _tabs = [TodayScreen(), TopicsScreen(), PlanScreen(), ExamsScreen(), SportScreen(), CoachScreen()];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (s.deviceMode == 'tablet') {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: GameWatcher(child: AlarmWatcher(
          child: TabletShell(index: index, onSelect: go, children: _tabs),
        ),)
      );
    }
    final tabs = TabFade(index: index, child: IndexedStack(key: _tabsKey, index: index, children: _tabs));
    void select(int i) {
      HapticFeedback.selectionClick();
      go(i);
    }

    // Telefon yan çevrilince: alt menü yerine solda dar menü, içerik tüm yükseklikte.
    if (phoneLandscape(context, s)) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: GameWatcher(child: AlarmWatcher(
          child: Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  PhoneRail(index: index, onSelect: select),
                  VerticalDivider(width: 1, color: p.border),
                  Expanded(child: tabs),
                ],
              ),
            ),
          ),
        ),)
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: GameWatcher(child: AlarmWatcher(
        child: Scaffold(
          body: tabs,
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.border)),
            ),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: select,
              destinations: [
                for (final t in shellTabs) NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.phoneLabel),
              ],
            ),
          ),
        ),
      ),)
    );
  }
}


class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.details});
  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    final stack = (details.stack?.toString() ?? '').split('\n').where((l) => l.trim().isNotEmpty).take(6).join('\n');
    final nav = Navigator.maybeOf(context);
    return Material(
      color: const Color(0xFF14121F),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Bu bölüm açılırken bir sorun çıktı',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Bu ekranın görüntüsünü al ve gönder; verilerin güvende.',
                style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 10),
            SelectableText(
              '${details.exceptionAsString()}\n${details.context?.toDescription() ?? ''}\n$stack',
              style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 11.5, fontFamily: 'monospace'),
            ),
            if (nav != null && nav.canPop()) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => nav.popUntil((r) => r.isFirst),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Geri dön'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
