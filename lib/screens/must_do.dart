import 'package:material_ui/material_ui.dart';

import '../goal.dart';
import '../lock.dart';
import '../main.dart';
import '../routine.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'dershane_screen.dart' show openDershaneScreen;
import 'goal_screen.dart' show atlasNetsFor, openGoalScreen;
import 'school_screen.dart' show openSchoolScreen;
import 'tablet_shell.dart' show BacklogCard;
import 'level_scan.dart' show openLevelScan;
import 'today_log.dart' show showDictationSheet;

/// Önem sırası: 0 acil (kırmızı), 1 önemli (turuncu), 2 bilgi.
class MustItem {
  MustItem(this.level, this.icon, this.title, this.sub, {this.onTap});
  final int level;
  final IconData icon;
  final String title, sub;
  final void Function(BuildContext)? onTap;
}

/// "Bunu yapmadan bırakma": bugün bitirmen gerekenler ve önemli uyarılar.
List<MustItem> mustDoItems(AppState s, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final t0 = dayOf(n);
  final out = <MustItem>[];

  // Saat hedefi: bugün ne kadar çalıştın, plan yaptın mı.
  if (s.selfPlan) {
    final h = s.hourTargets;
    final st = s.pickStats(t0);
    final done = st.studied + s.liveMinutes(t0);
    if (st.planned == 0 && done < h.target) {
      out.add(
        MustItem(
          1,
          Icons.record_voice_over_rounded,
          'Bugün ne çalışacağını seçmedin',
          'Hedefin ${fmtMinutes(h.target)}. Söyle yeter: "bugün 1 saat türev, 1 saat paragraf…"',
          onTap: (c) => showDictationSheet(c, plan: true),
        ),
      );
    } else if (st.planned > h.max) {
      out.add(
        MustItem(
          1,
          Icons.warning_amber_rounded,
          'Planın max\'ı aşıyor',
          'Planladığın ${fmtMinutes(st.planned)} > max ${fmtMinutes(h.max)}. Birini başka güne taşı.',
        ),
      );
    }
    if (done >= h.max) {
      out.add(MustItem(2, Icons.bedtime_rounded, 'Maksimuma ulaştın', 'Bugünlük yeter; dinlen, yarın taze başla.'));
    } else if (done >= h.target) {
      out.add(MustItem(2, Icons.check_circle_rounded, 'Bugünün hedefi tamam 🎉', '${fmtMinutes(done)} çalıştın. Helal.'));
    } else if (done < h.min) {
      out.add(
        MustItem(
          n.hour >= 19 ? 0 : 1,
          Icons.hourglass_bottom_rounded,
          'Minimuma ${fmtMinutes(h.min - done)} kaldı',
          done == 0
              ? 'Bugün en az ${fmtMinutes(h.min)} demiştin. Kronometreyi başlat, gerisi gelir.'
              : '${fmtMinutes(done)} çalıştın; en az ${fmtMinutes(h.min)} demiştin.',
        ),
      );
    }
  }

  // Bugünün görevleri ve ödevleri
  final g = gateOf(s);
  if (!s.selfPlan && (g.total > 0 || g.homeworkLeft > 0)) {
    out.add(
      g.open
          ? MustItem(
              2,
              Icons.check_circle_rounded,
              'Bugünün işleri bitti',
              'Helal. İstersen tekrar ya da fazladan soru çöz.',
            )
          : MustItem(
              0,
              Icons.today_rounded,
              'Bugün ${g.left} iş kaldı',
              '~${fmtMinutes(g.minutesLeft)} • önce en kısasından başla',
            ),
    );
  }

  // Yaklaşan ödevler (yarın ve sonrası, 3 gün içinde)
  final hw = [
    for (final h in s.homework)
      if (!h.done && dayOf(h.due).isAfter(t0) && daysBetween(t0, dayOf(h.due)) <= 3) h,
  ]..sort((a, b) => a.due.compareTo(b.due));
  for (final h in hw.take(3)) {
    final d = daysBetween(t0, dayOf(h.due));
    out.add(
      MustItem(
        1,
        Icons.assignment_rounded,
        'Ödev: ${h.title}',
        d == 1 ? 'Yarına teslim' : '$d gün sonra teslim',
        onTap: openDershaneScreen,
      ),
    );
  }

  // Okul sınavları (7 gün içinde)
  for (final e in s.schoolExams.where((e) => e.pending)) {
    final d = daysBetween(t0, dayOf(e.date));
    if (d < 0 || d > 7) continue;
    out.add(
      MustItem(
        d <= 2 ? 0 : 1,
        Icons.school_rounded,
        '${e.course} ${e.label}',
        d == 0 ? 'Bugün! Son tekrarını yap.' : '$d gün kaldı • konularını tekrar et',
        onTap: openSchoolScreen,
      ),
    );
  }

  // Kaçırılan görevler ve tekrarlar
  final missed = s.missedCount;
  if (missed > 0 && !s.selfPlan) {
    out.add(
      MustItem(
        missed >= 5 ? 0 : 1,
        Icons.inventory_2_rounded,
        '$missed görev birikti',
        'Dokun, günlere bölüp planla; yığılmasın.',
        onTap: (c) => showModalBottomSheet(
          context: c,
          isScrollControlled: true,
          builder: (_) => AppScope(
            state: AppScope.read(c),
            child: const SafeArea(
              child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: BacklogCard()),
            ),
          ),
        ),
      ),
    );
  }
  final rev = s.dueReviews(t0).length;
  if (rev > 0) {
    out.add(
      MustItem(
        1,
        Icons.replay_rounded,
        '$rev konunun tekrar zamanı geldi',
        'Her birine 15 dk özet + 10 soru yeter; unutma eğrisini sıfırlar.',
      ),
    );
  }

  // Haftalık soru hedefi
  final wq = weekQuestions(s, t0);
  if (wq.target > 0 && wq.behind(t0)) {
    out.add(
      MustItem(
        1,
        Icons.edit_note_rounded,
        'Haftalık soruda gerisin',
        '${fmtInt(wq.total)}/${fmtInt(wq.target)} • bugün en az ${fmtInt(wq.perDayNeeded(t0))} soru çöz',
      ),
    );
  }

  // Deneme aralığı
  final last = s.mockExams.isEmpty ? null : s.mockExams.map((e) => e.date).reduce((a, b) => a.isAfter(b) ? a : b);
  final since = last == null ? null : daysBetween(dayOf(last), t0);
  if (since == null || since >= 14) {
    out.add(
      MustItem(
        2,
        Icons.timer_rounded,
        since == null ? 'Hiç deneme girmedin' : '$since gündür deneme yok',
        'Haftada en az 1 deneme çöz ve gir; nerede olduğunu o gösterir.',
        onTap: (c) => HomeShell.goTo(c, 3),
      ),
    );
  }

  // Seviye tespiti yapılmadıysa
  var measured = 0, total = 0;
  for (final e in s.curriculum.exams) {
    final pr = s.examProgress(e);
    measured += pr.measured;
    total += pr.total;
  }
  if (total > 0 && measured < total * 0.3) {
    out.add(
      MustItem(
        1,
        Icons.speed_rounded,
        'Seviyeni ölç ($measured/$total konu)',
        'Her konuya 0–4 ver; bildiklerini baştan çalışma, plan zayıflarına odaklansın.',
        onTap: (c) => openLevelScan(c),
      ),
    );
  }

  // Hedef temposu
  final goal = s.settings.goal;
  if (goal == null) {
    out.add(
      MustItem(
        2,
        Icons.flag_rounded,
        'Hedef seçmedin',
        'Bölüm + sıralama seç, ne kadar çalışman gerektiğini hesaplayayım.',
        onTap: openGoalScreen,
      ),
    );
  } else {
    final plan = buildGoalPlan(s, goal, atlasNets: atlasNetsFor(goal));
    for (final pi in plan.pace.where((x) => x.verdict == -1).take(2)) {
      out.add(
        MustItem(
          1,
          Icons.trending_down_rounded,
          '${pi.label}: geridesin',
          pi.hint.isNotEmpty ? pi.hint : 'Hedefin için ${pi.target.round()} ${pi.unit} olmalı.',
          onTap: openGoalScreen,
        ),
      );
    }
  }

  out.sort((a, b) => a.level.compareTo(b.level));
  return out;
}

class MustDoCard extends StatefulWidget {
  const MustDoCard({super.key});

  @override
  State<MustDoCard> createState() => _MustDoCardState();
}

class _MustDoCardState extends State<MustDoCard> {
  bool all = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final items = mustDoItems(s);
    final g = gateOf(s);
    if (items.isEmpty) return const SizedBox.shrink();
    final self = s.selfPlan;
    final h = s.hourTargets;
    final studied = s.totalsBetween(today(), today()).minutes + s.liveMinutes(today());
    Color col(int l) => switch (l) {
      0 => p.danger,
      1 => const Color(0xFFF59E0B),
      _ => p.info,
    };
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Icon(Icons.priority_high_rounded, color: p.accent, size: 20),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('Yapman gerekenler', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                ),
                if (!self && g.total > 0)
                  Text(
                    '${g.done}/${g.total}',
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
              ],
            ),
          ),
          if (!self && g.total > 0) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Bar(value: g.progress, color: g.open ? p.success : p.accent),
            ),
          ],
          if (self && h.target > 0) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Bar(value: studied / h.target, color: studied >= h.target ? p.success : p.accent),
            ),
          ],
          const SizedBox(height: 6),
          for (final it in (all ? items : items.take(4)))
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: it.onTap == null ? null : () => it.onTap!(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: col(it.level).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(it.icon, size: 17, color: col(it.level)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(it.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          Text(it.sub, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.3)),
                        ],
                      ),
                    ),
                    if (it.onTap != null)
                      Icon(Icons.chevron_right_rounded, color: p.faint, size: 20)
                    else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          if (items.length > 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => all = !all),
                child: Text(all ? 'Daha az göster' : '+${items.length - 4} uyarı daha'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 2, 8, 4),
            child: Text(
              'Kilit yok; kendi irademle yapıyorum. 💪',
              style: TextStyle(color: p.faint, fontSize: 11.5, fontStyle: FontStyle.italic),
            ),
          ),
        ],
      ),
    );
  }
}
