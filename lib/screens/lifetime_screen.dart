import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../lifetime.dart';
import '../models.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'report_actions.dart' show shareLifetimeReport;

/// "Bugüne kadarki analiz": tüm kayıtların özeti, grafikleri ve yorumları. Ekranda tek bölüm görünür; PDF düğmesi hepsini bir arada kaydeder.
class LifetimeScreen extends StatefulWidget {
  const LifetimeScreen({super.key, this.initial = 0});
  final int initial;

  @override
  State<LifetimeScreen> createState() => _LifetimeScreenState();
}

const _amber = Color(0xFFF5B731);
const _purple = Color(0xFF8B5CF6);

const lifetimeSections = ['Özet', 'Haftalar', 'Günler', 'Saatler', 'Dersler', 'Konular', 'Alışkanlık', 'Denemeler'];

class _LifetimeScreenState extends State<LifetimeScreen> {
  late int tab = widget.initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = buildLifetime(s);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bugüne kadarki analiz'),
        actions: [
          TextButton.icon(
            onPressed: () => shareLifetimeReport(context),
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
            label: const Text('PDF'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              // Bölümler: hepsi görünür (telefonda iki satır), seçilen tek bölüm aşağıda açılır.
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < lifetimeSections.length; i++)
                      ChoiceChip(
                        label: Text(lifetimeSections[i]),
                        selected: tab == i,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setState(() => tab = i),
                      ),
                  ],
                ),
              ),
              Divider(height: 10, color: p.border),
              Expanded(
                child: ListView(
                  key: ValueKey(tab),
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
                  children: r.isEmpty
                      ? [
                          const EmptyState(
                            icon: Icons.insights_rounded,
                            title: 'Henüz kayıt yok',
                            message: 'Kronometreyle ya da elle kayıt girdikçe analiz burada dolar.',
                          ),
                        ]
                      : switch (tab) {
                          0 => _summary(context, r, p),
                          1 => _weeks(context, r, p),
                          2 => _days(context, r, p),
                          3 => _hours(context, r, p),
                          4 => _subjects(context, r, p),
                          5 => _topics(context, r, p),
                          6 => _habits(context, r, p),
                          _ => _exams(context, r, p),
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bölümler
  // ---------------------------------------------------------------------------

  List<Widget> _summary(BuildContext context, LifetimeReport r, Palette p) {
    final t = r.total;
    return [
      Text(
        '${fmtDate(r.first!)} – bugün • ${r.spanDays} gün • ${fmtInt(t.logs)} kayıt${r.exams.isEmpty ? '' : ' • ${r.exams.length} deneme'}',
        style: TextStyle(color: p.muted, fontSize: 12.5),
      ),
      const SizedBox(height: 10),
      _Tiles(tiles: [
        ('Toplam süre', lifeHours(t.minutes), fmtMinutes(t.minutes), Icons.timer_rounded, p.info),
        ('Çözülen soru', fmtInt(t.questions), t.perHour == null ? 'saatte soru: —' : 'saatte ${t.perHour!.round()} soru', Icons.edit_note_rounded, p.accent),
        ('Doğruluk', t.acc == null ? '—' : '%${(t.acc! * 100).round()}', t.gq == 0 ? 'doğru/yanlış girilmemiş' : '${fmtInt(t.gq)} soruda', Icons.check_circle_rounded, p.success),
        ('Çalışılan gün', '${r.activeDays} / ${r.spanDays}', 'en uzun seri ${r.longestStreak} gün', Icons.calendar_month_rounded, p.accent),
        ('Günlük ortalama', fmtMinutes(r.avgActive), 'tüm günlere yayınca ${fmtMinutes(r.avgAll)}', Icons.av_timer_rounded, p.info),
        ('Şu anki seri', '${r.currentStreak} gün', r.bestDay == null ? '' : 'en iyi gün ${fmtDateShort(r.bestDay!)}', Icons.local_fire_department_rounded, p.danger),
        ('Yanlış', fmtInt(t.gw), t.gq == 0 ? '' : '${fmtBigNet(t.gw / 4)} net götürdü', Icons.cancel_rounded, p.danger),
        ('YKS\'ye kalan', r.daysToExam > 0 ? '${r.daysToExam} gün' : '—', fmtDate(r.s.settings.examDate), Icons.flag_rounded, p.muted),
      ]),
      const _T('Genel değerlendirme'),
      for (final n in r.notes) _NoteCard(note: n),
      if (r.tips.isNotEmpty) ...[
        const _T('Ne yapmalısın?'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final x in r.tips)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: p.accent)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(x, style: const TextStyle(height: 1.35, fontSize: 13.5))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: () => shareLifetimeReport(context),
        icon: const Icon(Icons.picture_as_pdf_rounded),
        label: const Text('PDF olarak kaydet'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      ),
      const SizedBox(height: 6),
      Text(
        'Kapaklı bir defter: cevap haritası, yorumlar, grafikler, 7 günlük taslak ve ham tablolar.',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.faint, fontSize: 12),
      ),
    ];
  }

  List<Widget> _weeks(BuildContext context, LifetimeReport r, Palette p) {
    final s = r.s;
    final weeks = r.weeks.length > 12 ? r.weeks.sublist(r.weeks.length - 12) : r.weeks;
    final weekTarget = (s.settings.dailyMinutes <= 0 ? 240 : s.settings.dailyMinutes) * 7 / 60;
    final wq = s.settings.weeklyQuestions;
    final isNow = [for (final w in weeks) sameDay(w.start, r.weeks.last.start)];
    return [
      Text(
        'Haftalar ${trWeekdays[s.settings.planDay - 1].toLowerCase()} başlar. Sarı: bu hafta${wq > 0 ? ', yeşil: $wq soru hedefini tutan hafta' : ''}.',
        style: TextStyle(color: p.muted, fontSize: 12.5),
      ),
      const _T('Haftalık süre (saat)', padding: EdgeInsets.fromLTRB(4, 14, 4, 10)),
      Panel(
        child: _Bars(
          values: [for (final w in weeks) w.a.minutes / 60],
          labels: [for (final w in weeks) '${w.start.day}.${w.start.month}'],
          tops: [for (final w in weeks) w.a.minutes == 0 ? '' : lifeHours(w.a.minutes).replaceAll(' sa', '')],
          colors: [for (var i = 0; i < weeks.length; i++) isNow[i] ? _amber : p.info],
          line: weekTarget,
          lineLabel: 'hedef\n${weekTarget.round()} sa',
        ),
      ),
      const _T('Haftalık soru'),
      Panel(
        child: _Bars(
          values: [for (final w in weeks) w.a.questions.toDouble()],
          labels: [for (final w in weeks) '${w.start.day}.${w.start.month}'],
          tops: [for (final w in weeks) w.a.questions == 0 ? '' : '${w.a.questions}'],
          colors: [for (var i = 0; i < weeks.length; i++) wq > 0 && weeks[i].a.questions >= wq ? p.success : (isNow[i] ? _amber : p.info)],
          line: wq > 0 ? wq.toDouble() : null,
          lineLabel: wq > 0 ? 'hedef\n$wq' : null,
        ),
      ),
      const _T('Hafta hafta'),
      for (final w in r.weeks.reversed.take(16))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            borderColor: sameDay(w.start, r.weeks.last.start) ? _amber.withValues(alpha: .6) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('${fmtDateShort(w.start)} – ${fmtDateShort(addDays(w.start, 6))}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    Text('${lifeHours(w.a.minutes)} • ${w.activeDays} gün', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    '${fmtInt(w.a.questions)} soru',
                    if (w.a.gq > 0) '${w.a.gc} D / ${w.a.gw} Y / ${math.max(0, w.a.gq - w.a.gc - w.a.gw)} B',
                    if (w.a.acc != null) '%${(w.a.acc! * 100).round()} doğru',
                  ].join(' • '),
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _days(BuildContext context, LifetimeReport r, Palette p) {
    final s = r.s;
    final t0 = dayOf(r.now);
    final tgt = s.hourTargets;
    final days = [for (var i = 29; i >= 0; i--) addDays(t0, -i)];
    final (a, b) = r.window(30);
    final order = [for (var i = 0; i < 7; i++) (s.settings.planDay - 1 + i) % 7];
    final avg = [for (final i in order) r.weekdayCount[i] == 0 ? 0.0 : r.weekdayMinutes[i] / r.weekdayCount[i]];
    return [
      const _T('Son 30 gün (saat)', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Bars(
              values: [for (final d in days) (r.byDay[d]?.minutes ?? 0) / 60],
              labels: [for (final d in days) '${d.day}'],
              colors: [
                for (final d in days)
                  (r.byDay[d]?.minutes ?? 0) >= s.targetFor(d) ? p.success : ((r.byDay[d]?.minutes ?? 0) >= tgt.min && tgt.min > 0 ? _amber : p.danger.withValues(alpha: .75)),
              ],
              line: tgt.target / 60,
              lineLabel: 'hedef',
            ),
            const SizedBox(height: 10),
            Text(
              'Yeşil hedefi tuttu, sarı asgariyi geçti, kırmızı altında kaldı. Son 30 gün ${lifeHours(a.minutes)}, ${fmtInt(a.questions)} soru'
              '${b.minutes > 0 ? ' (önceki 30 gün ${lifeHours(b.minutes)}, ${fmtInt(b.questions)} soru)' : ''}.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
            ),
          ],
        ),
      ),
      _T('Haftanın günleri (ortalama)', trailing: Text('mor: hafta sonu', style: TextStyle(fontSize: 12, color: p.faint))),
      Panel(
        child: _Bars(
          values: [for (final v in avg) v / 60],
          labels: [for (final i in order) trWeekdaysShort[i]],
          tops: [for (final v in avg) v <= 0 ? '' : fmtMinutes(v.round())],
          colors: [for (final i in order) i >= 5 ? _purple : p.info],
        ),
      ),
      if (r.pastDays > 0) ...[
        const _T('Hedefleri tutma'),
        Panel(
          child: Column(
            children: [
              _HRow(name: 'Günlük hedef (${fmtMinutes(tgt.target)})', ratio: r.daysTarget / r.pastDays, color: p.success, right: '${r.daysTarget} / ${r.pastDays} gün'),
              if (tgt.min > 0) _HRow(name: 'Asgari (${fmtMinutes(tgt.min)})', ratio: r.daysMin / r.pastDays, color: _amber, right: '${r.daysMin} / ${r.pastDays} gün'),
              if (r.pastWeeks > 0 && s.settings.weeklyQuestions > 0)
                _HRow(name: 'Haftalık ${fmtInt(s.settings.weeklyQuestions)} soru', ratio: r.weeksGoal / r.pastWeeks, color: p.info, right: '${r.weeksGoal} / ${r.pastWeeks} hafta'),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _hours(BuildContext context, LifetimeReport r, Palette p) {
    final pk = r.peakHours;
    final hours = [for (var h = 0; h < 24; h++) h];
    return [
      const _T('Günün saatleri (toplam saat)', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Bars(
              values: [for (final h in hours) r.hourMinutes[h] / 60],
              labels: [for (final h in hours) h.toString().padLeft(2, '0')],
              colors: [for (final h in hours) pk != null && (h == pk.$1 || h == (pk.$1 + 1) % 24) ? _amber : p.info],
              height: 170,
            ),
            const SizedBox(height: 10),
            Text(
              pk == null
                  ? 'Kayıtların saatine göre toplam çalışma.'
                  : 'En yoğun aralık ${pk.$1.toString().padLeft(2, '0')}:00–${pk.$2.toString().padLeft(2, '0')}:00 (sarı). Saatler kayıtların başlangıç ve bitişine göre dağıtılır.',
              style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
            ),
          ],
        ),
      ),
      const _T('Saat saat'),
      Panel(
        child: Column(
          children: [
            for (final h in [...hours]..sort((a, b) => r.hourMinutes[b].compareTo(r.hourMinutes[a])))
              if (r.hourMinutes[h] > 0)
                _HRow(
                  name: '${h.toString().padLeft(2, '0')}:00–${((h + 1) % 24).toString().padLeft(2, '0')}:00',
                  ratio: r.hourMinutes[h] / math.max(1, r.hourMinutes.reduce(math.max)),
                  color: p.info,
                  right: lifeHours(r.hourMinutes[h]),
                ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _subjects(BuildContext context, LifetimeReport r, Palette p) {
    final t = r.total;
    final t0 = dayOf(r.now);
    final list = [for (final x in r.subjects) if (x.a.minutes > 0 || x.a.questions > 0) x];
    final mx = list.isEmpty ? 1 : math.max(1, list.first.a.minutes);
    final bl = math.max(0, t.gq - t.gc - t.gw);
    return [
      if (t.gq > 0) ...[
        const _T('Doğru, yanlış, boş', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Stack3(values: [t.gc, t.gw, bl], colors: [p.success, p.danger, _amber]),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _Legend(color: p.success, text: 'Doğru ${fmtInt(t.gc)} (%${(t.gc * 100 / t.gq).round()})'),
                  _Legend(color: p.danger, text: 'Yanlış ${fmtInt(t.gw)} (%${(t.gw * 100 / t.gq).round()})'),
                  _Legend(color: _amber, text: 'Boş ${fmtInt(bl)} (%${(bl * 100 / t.gq).round()})'),
                ],
              ),
              if (t.ungraded > 0) ...[
                const SizedBox(height: 8),
                Text('${fmtInt(t.ungraded)} sorunun doğru/yanlışı girilmemiş; doğruluğa katılmadı.', style: TextStyle(color: p.faint, fontSize: 12)),
              ],
            ],
          ),
        ),
      ],
      _T('Dersler', trailing: Text('${list.length} ders', style: TextStyle(color: p.faint, fontSize: 12))),
      Panel(
        child: Column(
          children: [
            for (final x in list)
              _HRow(
                name: x.name,
                ratio: x.a.minutes / mx,
                color: _acc(p, x.a.acc) ?? p.info,
                right: '${lifeHours(x.a.minutes)} • %${t.minutes == 0 ? 0 : (x.a.minutes * 100 / t.minutes).round()}',
                sub: [
                  '${fmtInt(x.a.questions)} soru',
                  if (x.a.gq > 0) '${x.a.gc} D / ${x.a.gw} Y',
                  if (x.a.acc != null) '%${(x.a.acc! * 100).round()} doğru',
                  if (x.last != null) daysBetween(x.last!, t0) == 0 ? 'bugün' : '${daysBetween(x.last!, t0)} gün önce',
                ].join(' • '),
                subColor: x.last != null && daysBetween(x.last!, t0) >= 14 ? p.danger : null,
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text('Çubuğun rengi doğruluk: yeşil %70 ve üstü, sarı %50–70, kırmızı altı. Kırmızı tarih: 14 gündür çalışılmadı.', style: TextStyle(color: p.faint, fontSize: 12)),
    ];
  }

  List<Widget> _topics(BuildContext context, LifetimeReport r, Palette p) {
    final top = r.topics.take(20).toList();
    final mx = top.isEmpty ? 1 : math.max(1, top.first.a.minutes);
    final weak = [for (final x in r.topics) if (x.a.gq >= 15 && x.a.acc! < .6) x]..sort((a, b) => a.a.acc!.compareTo(b.a.acc!));
    return [
      if (weak.isNotEmpty) ...[
        const _T('Doğruluğu düşük konular', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
        Panel(
          color: p.danger.withValues(alpha: .06),
          borderColor: p.danger.withValues(alpha: .3),
          child: Column(
            children: [
              for (final x in weak.take(10))
                _HRow(
                  name: x.name,
                  ratio: x.a.acc!,
                  color: _acc(p, x.a.acc)!,
                  right: '%${(x.a.acc! * 100).round()}',
                  sub: '${x.subject} • ${x.a.gc} D / ${x.a.gw} Y • ${fmtInt(x.a.gq)} soru',
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text('En az 15 sorusunun sonucunu girdiğin ve %60\'ın altında kalan konular.', style: TextStyle(color: p.faint, fontSize: 12)),
      ],
      _T('En çok çalıştığın konular', trailing: Text('${r.topics.length} konu', style: TextStyle(color: p.faint, fontSize: 12))),
      if (top.isEmpty)
        Panel(child: Text('Konusu seçilmiş kayıt yok.', style: TextStyle(color: p.muted)))
      else
        Panel(
          child: Column(
            children: [
              for (final x in top)
                _HRow(
                  name: x.name,
                  ratio: x.a.minutes / mx,
                  color: _acc(p, x.a.acc) ?? p.info,
                  right: lifeHours(x.a.minutes),
                  sub: [
                    x.subject,
                    if (x.a.questions > 0) '${fmtInt(x.a.questions)} soru',
                    if (x.a.acc != null) '%${(x.a.acc! * 100).round()} doğru',
                    if (x.status == TopicStatus.done) 'bitti',
                  ].join(' • '),
                ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _habits(BuildContext context, LifetimeReport r, Palette p) {
    List<Widget> rows(Map<String, LifeAgg> m, String Function(String) name, Color c) {
      final es = m.entries.where((e) => e.value.minutes > 0 || e.value.questions > 0).toList()..sort((a, b) => b.value.minutes.compareTo(a.value.minutes));
      final mx = es.isEmpty ? 1 : math.max(1, es.first.value.minutes);
      return [
        for (final e in es)
          _HRow(
            name: name(e.key),
            ratio: e.value.minutes / mx,
            color: c,
            right: lifeHours(e.value.minutes),
            sub: [
              '%${r.total.minutes == 0 ? 0 : (e.value.minutes * 100 / r.total.minutes).round()} süre',
              '${fmtInt(e.value.questions)} soru',
              if (e.value.acc != null) '%${(e.value.acc! * 100).round()} doğru',
            ].join(' • '),
          ),
      ];
    }

    final moodMax = r.byMood.values.fold<int>(1, (a, x) => math.max(a, x.minutes));
    final rateMax = r.ratingCount.values.fold<int>(1, (a, x) => math.max(a, x));
    return [
      const _T('Çalışma türü', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
      Panel(child: Column(children: rows(r.byKind, (x) => lifeKindNames[x] ?? x, _purple))),
      if (r.byPlace.keys.any((x) => x.isNotEmpty)) ...[
        const _T('Çalıştığın yer'),
        Panel(child: Column(children: rows(r.byPlace, lifePlaceName, p.info))),
      ],
      if (r.byMood.isNotEmpty) ...[
        const _T('Ruh hâli'),
        Panel(
          child: Column(
            children: [
              for (var i = 4; i >= 0; i--)
                if (r.byMood[i] != null)
                  _HRow(
                    name: lifeMoodNames[i],
                    ratio: r.byMood[i]!.minutes / moodMax,
                    color: i >= 3 ? p.success : (i == 2 ? p.info : p.danger),
                    right: lifeHours(r.byMood[i]!.minutes),
                    sub: [
                      '${r.byMood[i]!.logs} oturum',
                      if (r.byMood[i]!.acc != null) '%${(r.byMood[i]!.acc! * 100).round()} doğru',
                    ].join(' • '),
                  ),
            ],
          ),
        ),
      ],
      if (r.ratingCount.isNotEmpty) ...[
        const _T('Oturum değerlendirmesi'),
        Panel(
          child: Column(
            children: [
              for (var i = 3; i >= 0; i--)
                if (r.ratingCount[i] != null)
                  _HRow(
                    name: lifeRatingNames[i],
                    ratio: r.ratingCount[i]! / rateMax,
                    color: i >= 2 ? p.success : (i == 1 ? _amber : p.danger),
                    right: '${r.ratingCount[i]} oturum',
                  ),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _exams(BuildContext context, LifetimeReport r, Palette p) {
    final out = <Widget>[];
    for (final kind in ['TYT', 'AYT']) {
      final ex = [for (final m in r.exams) if (m.kind == kind) m];
      if (ex.isEmpty) continue;
      final shown = ex.length > 12 ? ex.sublist(ex.length - 12) : ex;
      final best = ex.map((x) => x.net).reduce(math.max);
      out.addAll([
        _T('$kind denemeleri (net)', padding: out.isEmpty ? const EdgeInsets.fromLTRB(4, 4, 4, 10) : null),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Bars(
                values: [for (final m in shown) math.max(0, m.net)],
                labels: [for (final m in shown) '${m.date.day}.${m.date.month}'],
                tops: [for (final m in shown) fmtNet(m.net)],
                colors: [for (final m in shown) m.net == best ? p.success : (kind == 'TYT' ? p.info : _purple)],
              ),
              const SizedBox(height: 10),
              Text(
                '${ex.length} deneme • ilk ${fmtNet(ex.first.net)}, son ${fmtNet(ex.last.net)}, en iyi ${fmtNet(best)} net • ortalama ${fmtNet(ex.fold(0.0, (a, m) => a + m.net) / ex.length)}',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ]);
    }
    if (out.isEmpty) {
      out.add(const EmptyState(icon: Icons.assignment_rounded, title: 'Henüz deneme yok', message: 'Deneme ekledikçe netlerin burada grafikle görünür.'));
    }
    return out;
  }
}

/// Bölüm başlığı: Türkçe büyük harf ("i" → "İ", "ı" → "I").
class _T extends StatelessWidget {
  const _T(this.title, {this.trailing, this.padding});
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => SectionTitle(title.replaceAll('i', 'İ'), trailing: trailing, padding: padding);
}

Color? _acc(Palette p, double? a) => a == null ? null : (a >= .7 ? p.success : (a >= .5 ? _amber : p.danger));

/// Saat: "51 sa", "13,8 sa", "45 dk".
String lifeHours(int minutes) {
  if (minutes < 60) return '$minutes dk';
  final h = minutes / 60;
  return h >= 100 ? '${fmtInt(h.round())} sa' : '${h.toStringAsFixed(1).replaceAll('.', ',').replaceFirst(',0', '')} sa';
}

// ---------------------------------------------------------------------------
// Parçalar
// ---------------------------------------------------------------------------

class _Tiles extends StatelessWidget {
  const _Tiles({required this.tiles});
  final List<(String, String, String, IconData, Color)> tiles;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 640 ? 4 : 2;
        final w = (c.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, value, sub, icon, color) in tiles)
              SizedBox(
                width: w,
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  radius: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 15, color: color),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(value, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.text, letterSpacing: -0.4)),
                      ),
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.faint)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note});
  final LifeNote note;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (c, tag) = switch (note.tone) {
      LifeTone.good => (p.success, 'İyi gidiyor'),
      LifeTone.warn => (p.danger, 'Dikkat'),
      LifeTone.info => (p.info, 'Bilgi'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        color: c.withValues(alpha: .06),
        borderColor: c.withValues(alpha: .3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Tag(tag, color: c),
                const SizedBox(width: 8),
                Expanded(child: Text(note.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
              ],
            ),
            const SizedBox(height: 6),
            Text(note.text, style: const TextStyle(height: 1.4, fontSize: 13.5)),
          ],
        ),
      ),
    );
  }
}

/// Ad + sağda değer, altında çubuk ve küçük açıklama.
class _HRow extends StatelessWidget {
  const _HRow({required this.name, required this.ratio, required this.color, required this.right, this.sub, this.subColor});
  final String name;
  final double ratio;
  final Color color;
  final String right;
  final String? sub;
  final Color? subColor;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
              const SizedBox(width: 8),
              Text(right, style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 5),
          Bar(value: ratio, color: color, height: 7),
          if (sub != null && sub!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(sub!, style: TextStyle(color: subColor ?? p.faint, fontSize: 11.5)),
          ],
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: 5),
      Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
    ],
  );
}

/// Yan yana üç renkli yatay çubuk (doğru / yanlış / boş).
class _Stack3 extends StatelessWidget {
  const _Stack3({required this.values, required this.colors});
  final List<int> values;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final total = values.fold(0, (a, b) => a + b);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 16,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < values.length; i++)
              if (values[i] > 0) Expanded(flex: (values[i] * 1000 / math.max(1, total)).round().clamp(1, 1000), child: ColoredBox(color: colors[i])),
          ],
        ),
      ),
    );
  }
}

/// Sütun grafiği: [tops] sütunların üstünde, [line] hedef çizgisi (yazısı sağ boşlukta).
class _Bars extends StatelessWidget {
  const _Bars({required this.values, required this.labels, this.colors, this.tops, this.line, this.lineLabel, this.height = 150});
  final List<double> values;
  final List<String> labels;
  final List<Color>? colors;
  final List<String>? tops;
  final double? line;
  final String? lineLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final n = values.length;
    final mx = values.fold(0.0, math.max);
    final hasLine = line != null && line! > 0;
    final topV = math.max(mx, hasLine ? line! : 0.0);
    final top = topV <= 0 ? 1.0 : topV;
    final room = height - (tops != null || hasLine ? 18 : 4);
    return LayoutBuilder(
      builder: (context, c) {
        final gutter = hasLine && lineLabel != null ? 40.0 : 0.0;
        final per = (c.maxWidth - gutter) / math.max(1, n);
        final every = per >= 24 ? 1 : (per >= 13 ? 2 : (per >= 9 ? 3 : 4));
        final showTops = tops != null && per >= 20;
        final y = hasLine ? line! / top * room : 0.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 1, color: p.border)),
                  if (hasLine) Positioned(left: 0, right: 0, bottom: y, child: Container(height: 1.2, color: p.danger.withValues(alpha: .55))),
                  if (hasLine && lineLabel != null)
                    Positioned(
                      right: 0,
                      bottom: y + 2,
                      child: SizedBox(
                        width: gutter,
                        child: Text(lineLabel!, textAlign: TextAlign.right, style: TextStyle(color: p.danger, fontSize: 9.5, fontWeight: FontWeight.w700, height: 1.1)),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    right: gutter,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < n; i++)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: per >= 20 ? 3 : 1),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (showTops && tops![i].isNotEmpty)
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(tops![i], style: TextStyle(fontSize: 10, color: p.muted, fontWeight: FontWeight.w700)),
                                    ),
                                  if (showTops) const SizedBox(height: 2),
                                  Container(
                                    height: values[i] <= 0 ? 0 : math.max(2.0, values[i] / top * room),
                                    decoration: BoxDecoration(
                                      color: colors?[i] ?? p.info,
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: EdgeInsets.only(right: gutter),
              child: Row(
                children: [
                  for (var i = 0; i < n; i++)
                    Expanded(
                      child: i % every == 0
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(labels[i], style: TextStyle(fontSize: 10, color: p.muted)),
                            )
                          : const SizedBox(),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Koç ekranındaki giriş kartı.
class LifetimeCard extends StatelessWidget {
  const LifetimeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final r = buildLifetime(s);
    final t = r.total;
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LifetimeScreen()));
    return Panel(
      onTap: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, color: p.accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('BUGÜNE KADARKİ ANALİZ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.muted)),
              ),
              Icon(Icons.chevron_right_rounded, color: p.faint),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            r.isEmpty
                ? 'Kayıt girdikçe tüm çalışmalarının analizi burada olur.'
                : '${lifeHours(t.minutes)} • ${fmtInt(t.questions)} soru${t.acc == null ? '' : ' • %${(t.acc! * 100).round()} doğru'} • ${r.activeDays} gün',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.3),
          ),
          const SizedBox(height: 4),
          Text('Saat, soru, yanlış, ders, konu, saatler ve denemeler; grafik ve yorumlarla. İstersen PDF olarak kaydet.', style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: open,
                  icon: const Icon(Icons.bar_chart_rounded, size: 18),
                  label: const Text('Analizi aç'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: r.isEmpty ? null : () => shareLifetimeReport(context),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: const Text('PDF kaydet'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
