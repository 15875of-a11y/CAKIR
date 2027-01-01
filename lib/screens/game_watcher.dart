import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../gamify.dart';
import '../util.dart' show fmtInt;
import '../widgets/celebrate.dart';
import '../widgets/common.dart';
import 'growth_screen.dart' show LevelOrb, Medal;

/// Yeni seviye ve yeni rozetleri kutlar. İlk açılışta sistemi tanıtır, eski rozetleri tek tek kutlamaz.
class GameWatcher extends StatefulWidget {
  const GameWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<GameWatcher> createState() => _GameWatcherState();
}

class _GameWatcherState extends State<GameWatcher> {
  bool ready = false;
  bool current = true;
  Timer? wait;

  @override
  void initState() {
    super.initState();
    // Açılış animasyonu bitsin, sonra bak.
    wait = Timer(const Duration(milliseconds: 2400), () {
      ready = true;
      _check();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context);
    // Üstte pencere/sayfa varken kutlama bekler; kapanınca burası yeniden çalışır.
    current = ModalRoute.isCurrentOf(context) ?? true;
    if (ready) WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    wait?.cancel();
    super.dispose();
  }

  void _check() {
    if (!mounted) return;
    final s = AppScope.read(context);
    if (!s.ready || !s.settings.onboarded) return;
    if (!current) return;
    final g = buildGame(s);
    final seen = s.seenLevel;
    if (seen == null) {
      s.markGameSeen(g.level, g.earned.keys);
      if (g.xp == 0) return;
      celebrate(
        context,
        title: 'Seviye ${g.level} • ${g.rank.name}',
        subtitle: 'XP ve rozet sistemi açıldı. Şimdiye kadarki emeğin sayıldı: ${fmtInt(g.xp)} XP, ${g.earned.length} rozet.',
        big: true,
        color: g.rank.color,
        hero: LevelOrb(level: g.level, pct: g.levelPct, color: g.rank.color, size: 110),
      );
      return;
    }
    final fresh = [for (final b in gameBadges) if (g.earned.containsKey(b.id) && !s.seenBadges.contains(b.id)) b];
    if (g.level > seen) {
      final rankUp = rankOf(seen) != g.rank;
      s.markGameSeen(g.level, g.earned.keys);
      celebrate(
        context,
        title: rankUp ? 'Yeni rütbe: ${g.rank.name}' : 'Seviye ${g.level}!',
        subtitle: rankUp ? g.rank.motto : 'Sıradaki seviyeye ${fmtInt(g.levelEnd - g.xp)} XP.${fresh.isEmpty ? '' : ' +${fresh.length} yeni rozet.'}',
        big: true,
        color: g.rank.color,
        hero: LevelOrb(level: g.level, pct: g.levelPct, color: g.rank.color, size: 110),
      );
      return;
    }
    if (fresh.isNotEmpty) {
      fresh.sort((a, b) => b.tier.compareTo(a.tier));
      final b = fresh.first;
      s.markGameSeen(g.level, g.earned.keys);
      celebrate(
        context,
        title: 'Rozet: ${b.name}',
        subtitle: '${b.desc}${fresh.length > 1 ? ' (+${fresh.length - 1} rozet daha)' : ''}',
        big: b.tier >= 1,
        color: tierColors[b.tier],
        icon: b.icon,
        hero: Medal(badge: b, earned: true, size: 96),
      );
    } else if (g.level < seen) {
      // Kayıt silinince seviye düşebilir: sessizce güncelle.
      s.markGameSeen(g.level, g.earned.keys);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
