// Analiz PDF'inin dili: kayıtlardan çıkan cümleler. Her sayı hesaplanır, tahminler "tahmini" diye yazılır,
// veri yoksa cümle de yoktur. Aynı kayıttan hep aynı metin çıkar.
import 'dart:math' as math;

import '../gamify.dart' show gameBadges;
import '../lifetime.dart';
import '../mistakes.dart';
import '../models.dart';
import '../projections.dart';
import '../util.dart';
import 'facts.dart';
import 'kit.dart';
import 'tr_ek.dart';

/// Kısa süre: "16 sa 40 dk" (satır sonunda bölünmez).
String dur(num minutes) => nb(fmtMinutes(minutes.round()));

/// Uzun süre: "212 saat", "7,5 saat", "45 dk".
String hours(num minutes) {
  if (minutes < 60) return nb('${minutes.round()} dk');
  final h = minutes / 60;
  return nb(h >= 20 ? '${fmtInt(h.round())} saat' : '${_d1(h)} saat');
}

/// Kısa saat: "212 sa", "7,5 sa".
String hShort(num minutes) {
  if (minutes < 60) return nb('${minutes.round()} dk');
  final h = minutes / 60;
  return nb(h >= 20 ? '${fmtInt(h.round())} sa' : '${_d1(h)} sa');
}

String _d1(double v) => v.toStringAsFixed(1).replaceAll('.', ',').replaceFirst(',0', '');
String d1(double v) => _d1(v);
String pct(double r) => '%${(r * 100).round()}';
String clock(int h) => '${(h % 24).toString().padLeft(2, '0')}.00';
String dm(DateTime d) => nb(fmtDateShort(d));
String dmy(DateTime d) => nb(fmtDate(d));
String dLong(DateTime d) => nb('${d.day} ${trMonths[d.month - 1]}');

/// "a, b ve c"
String andList(List<String> x) => x.length < 2 ? x.join() : '${x.sublist(0, x.length - 1).join(', ')} ve ${x.last}';

String cap(String s) => s.isEmpty ? s : '${s[0] == 'i' ? 'İ' : s[0].toUpperCase()}${s.substring(1)}';

/// Kısa konu adı.
String cut(String s, int n) => s.length <= n ? s : '${s.substring(0, n - 1).trimRight()}…';

/// "İyi giden / Dikkat / Bu hafta" notları için ağırlıklı cümle.
class _Say {
  _Say(this.w, this.text);
  final double w;
  final String text;
}

class Story {
  Story(this.f) : seed = f.r.total.minutes + f.r.total.questions * 3 + f.r.spanDays;
  final Facts f;
  final int seed;

  LifetimeReport get r => f.r;
  String get name => esc(r.name);

  /// Veriye göre hep aynı seçeneği verir.
  String pick(List<String> x, [int salt = 0]) => x[(seed + salt * 7) % x.length];

  String get winName => switch (f.win) { 28 => 'son 4 hafta', 14 => 'son 2 hafta', _ => 'son 7 gün' };
  String get prevName => switch (f.win) { 28 => 'önceki 4 hafta', 14 => 'önceki 2 hafta', _ => 'önceki 7 gün' };

  /// Son dönemin günlük ortalaması ve değişimi (oran); karşılaştırma yoksa null.
  double get perDay1 => f.w1.minutes / math.max(1, f.win);
  double get perDay0 => f.w0.minutes / math.max(1, f.win);
  double? get tempo => f.win == 0 || f.w0.minutes < 60 ? null : f.w1.minutes / f.w0.minutes - 1;
  double? get accMove => f.win == 0 || f.w1.gq < 40 || f.w0.gq < 40 ? null : f.w1.acc! - f.w0.acc!;

  String topicRef(LifeTopic t, {int max = 44}) => '${esc(cut(f.label(t), max))} ~~(${t.subject})~~';

  // ---------------------------------------------------------------------------
  // 1 · Bir bakışta
  // ---------------------------------------------------------------------------

  String get rangeText {
    if (r.first == null) return fmtDate(f.now);
    if (r.spanDays == 1) return '${fmtDate(f.t0)} · ilk günün hikâyesi';
    return '${fmtDate(r.first!)} – ${fmtDate(f.t0)} · ${r.spanDays} günün hikâyesi';
  }

  List<String> letter() {
    final t = r.total;
    final out = <String>[];
    final tyt = t.minutes / 165;
    final active = r.activeDays / math.max(1, r.spanDays);
    final often = active >= .8
        ? 'bunların ==${nEk(r.activeDays, Ek.sinde)}== masadaydın'
        : (active >= .5 ? 'bunların ==${nEk(r.activeDays, Ek.sinde)}== çalıştın' : 'yalnız ==${nEk(r.activeDays, Ek.sinde)}== çalışmışsın');
    if (r.spanDays == 1) {
      out.add('Defterine ilk satırı bugün yazdın: ==${hours(t.minutes)}== çalışıp ${nb('${fmtInt(t.questions)} soru')} çözdün.');
    } else {
      out.add(
        '${dLong(r.first!)} tarihinden bugüne ${nb('${r.spanDays} gün')} geçti; $often. '
        'Toplam ==${hours(t.minutes)}== çalışıp ${nb('${fmtInt(t.questions)} soru')} çözdün'
        '${tyt >= 2 ? '. Aynı süreye arka arkaya ${nb('${tyt.floor()} TYT denemesi')} sığardı.' : '.'}',
      );
    }

    final ch = tempo;
    if (ch != null) {
      final a = dur(perDay1), b = dur(perDay0);
      if (ch >= .07) {
        out.add('${cap(winName)} temponu yükselttin: günde ortalama ++$a++, $prevName $b idi. ${pick(const ['Bu çizgiyi koru.', 'Aynen böyle.', 'Alışkanlık tam böyle büyür.'], 1)}');
      } else if (ch <= -.10) {
        out.add('${cap(winName)} fren yapmışsın: günde ortalama !!$a!!, $prevName $b idi. Programı büyütmeden önce ${pick(const ['küçük ama her gün tutan bir hedef koy', 'boş geçen günleri kapat'], 2)}.');
      } else {
        out.add('Tempon oturmuş: $winName günde ortalama ==$a==, $prevName $b.');
      }
    } else if (f.win == 0) {
      out.add('Kayıtların henüz ${nb('${r.spanDays} günlük')}; eğilimler için erken, ama ilk izler aşağıda.');
    }

    final acc = t.acc;
    if (acc != null && t.gq >= 20) {
      final am = accMove;
      final lost = t.gw / 4;
      final move = am == null || am.abs() < .02
          ? ''
          : (am > 0 ? ' Üstelik $winName ${pEk(f.w1.acc!, Ek.e)} çıkmış.' : ' Ama $winName ${pEk(f.w1.acc!, Ek.e)} inmiş.');
      out.add('Sonucunu girdiğin her ${nb('100 sorudan')} ==${nb('${(acc * 100).round()} tanesi doğru')}==.$move'
          '${lost >= 5 ? ' Yanlışlar toplam ${nb('${fmtBigNet(lost)} net')} götürmüş; boş bırakmayı bilmek de puan.' : ''}');
    } else if (t.questions > 0) {
      out.add('Çözdüğün soruların çoğunda doğru ve yanlış sayısı yok. Sonuçları girersen bu defter zayıf konularını adıyla söyler.');
    }

    if (f.priorities.isNotEmpty) {
      final p = f.priorities.first;
      final q = p.freq.perExam;
      out.add('Sana en çok kazandıracak yer ${topicRef(p.life)}: doğruluğun !!${pct(p.acc!)}!!'
          '${q >= .3 ? ', YKS\'de yılda yaklaşık ${nb('${_d1(q)} soru')} geliyor' : ''}. {{konu|Öncelik listesine bak}}.');
    } else if (f.subs.isNotEmpty) {
      final x = f.subs.first;
      out.add('En çok emek verdiğin ders ==${x.name}==: ${hours(x.a.minutes)}.');
    }
    return out;
  }

  String get letterEnd => pick(const [
    'Bu defterden tek bir şey yapacaksan {{plan|7 günlük taslağı}} aç, yarınki ilk satırdan başla.',
    'Hepsini okumak şart değil: {{plan|7 günlük taslak}} ile başla, gerisi sırasıyla gelir.',
  ], 3);

  List<String> goodNotes() {
    final x = <_Say>[];
    final t = r.total;
    final active = r.activeDays / math.max(1, r.spanDays);
    if (active >= .7 && r.spanDays >= 10) x.add(_Say(3 + active, 'Her 10 günün ${nEk((active * 10).round().clamp(1, 10), Ek.sinde)} çalışmışsın.'));
    if (r.longestStreak >= 5) {
      x.add(_Say(3.2 + r.longestStreak / 20, '${nb('${r.longestStreak} gün')} hiç ara vermediğin bir serin var${f.streakFrom == null ? '' : ' (${dm(f.streakFrom!)} – ${dm(f.streakTo!)})'}.'));
    }
    final ch = tempo;
    if (ch != null && ch >= .07) x.add(_Say(4 + ch, 'Günlük süren ${pct(ch)} arttı ($winName).'));
    final am = accMove;
    if (am != null && am >= .02) x.add(_Say(4.2 + am * 5, 'Doğruluğun ${pEk(f.w0.acc!, Ek.den)} ${pEk(f.w1.acc!, Ek.e)} çıktı.'));
    for (final k in const ['TYT', 'AYT']) {
      final e = f.exams(k);
      if (e.length < 2) continue;
      final d = e.last.net - e.first.net;
      if (d >= 1) x.add(_Say(4.1 + d / 20, '$k netin ${fmtNet(e.first.net)} ile başladı, son denemede ${fmtNet(e.last.net)}.'));
    }
    final g = [for (final s in f.subs) if (s.ls.id != null && s.a.gq >= 40) s]..sort((a, b) => b.a.acc!.compareTo(a.a.acc!));
    if (g.isNotEmpty && g.first.a.acc! >= .65) x.add(_Say(2.8 + g.first.a.acc!, '${g.first.name} en sağlam dersin: doğruluk ${pct(g.first.a.acc!)}.'));
    if (f.solid.length >= 2) x.add(_Say(2.6, '${nb('${f.solid.length} konuda')} hem emek hem sonuç yerinde.'));
    if (r.pastDays >= 7 && f.dTarget / r.pastDays >= .5) x.add(_Say(3.4, 'Günlük hedefini ${nb('${f.dTarget} gün')} tuttun.'));
    if (f.mk.todo > 0 && f.mk.done / f.mk.todo >= .5) x.add(_Say(3.3, 'Yanlışlarının ${pEk(f.mk.done / f.mk.todo, Ek.sini)} kontrol etmişsin.'));
    if (x.isEmpty && t.minutes > 0) x.add(_Say(1, 'Başladın ve kayıt tuttun: en zor adım buydu.'));
    return _top(x);
  }

  List<String> warnNotes() {
    final x = <_Say>[];
    final t = r.total;
    final ch = tempo;
    if (ch != null && ch <= -.10) x.add(_Say(4.4 - ch, 'Günlük süren ${pct(-ch)} azaldı ($winName).'));
    final am = accMove;
    if (am != null && am <= -.03) x.add(_Say(4.2 - am * 5, 'Doğruluğun ${pEk(f.w0.acc!, Ek.den)} ${pEk(f.w1.acc!, Ek.e)} indi.'));
    final idle = idleSubjects();
    if (idle.isNotEmpty) x.add(_Say(3.9 + idle.first.daysSince(f.now) / 60, '${idle.first.name} ${nb('${idle.first.daysSince(f.now)} gündür')} bekliyor.'));
    final nv = neverSubjects();
    if (nv.isNotEmpty) {
      x.add(_Say(3.1 + nv.length / 20, nv.length <= 3 ? '${andList(nv)}: hiç kayıt yok.' : '${nb('${nv.length} derste')} hiç kaydın yok.'));
    }
    if (f.weak.isNotEmpty) {
      final w = f.weak.first;
      x.add(_Say(3.8, '${esc(cut(w.name, 34))}: ${nb('${w.a.gq} soruda')} doğruluk ${pct(w.a.acc!)}.'));
    }
    if (f.mk.left >= 20 && f.mk.todo > 0 && f.mk.done / f.mk.todo < .6) x.add(_Say(3.7, '${nb('${fmtInt(f.mk.left)} yanlış ve boş')} hâlâ geri dönülmeyi bekliyor.'));
    if (t.questions > 0 && t.ungraded > t.questions * .15 && t.ungraded >= 30) x.add(_Say(3.0, '${nb('${fmtInt(t.ungraded)} sorunun')} doğrusu, yanlışı girilmemiş.'));
    final named = [for (final s in f.subs) if (s.ls.id != null) s];
    if (named.length > 2 && named.first.a.minutes > t.minutes * .45) x.add(_Say(3.2, 'Sürenin ${pEk(named.first.a.minutes / t.minutes, Ek.si)} tek derse gitmiş: ${named.first.name}.'));
    if (f.longestGap >= 4) x.add(_Say(2.6 + f.longestGap / 30, 'En uzun aran ${nb('${f.longestGap} gün')} (${dm(f.gapFrom!)} – ${dm(f.gapTo!)}).'));
    if (r.spanDays >= 21 && f.dayAvg[f.bestWd] > 2 * math.max(1, f.dayAvg[f.worstWd])) {
      x.add(_Say(2.5, '${trWeekdays[f.worstWd]} günleri zayıf: ortalama ${dur(f.dayAvg[f.worstWd])}.'));
    }
    for (final k in const ['TYT', 'AYT']) {
      final e = f.exams(k);
      if (e.length >= 2 && e.last.net - e.first.net <= -1) x.add(_Say(4.1, '$k netin ilk denemeden ${nb('${fmtNet(e.first.net - e.last.net)} net')} geride.'));
    }
    if (x.isEmpty) x.add(_Say(1, 'Şu an göze batan bir açık yok; tempoyu koru.'));
    return _top(x);
  }

  List<String> doNotes() {
    final x = <String>[];
    if (f.priorities.isNotEmpty) {
      final p = f.priorities.first;
      x.add('${esc(cut(f.labelOf(p.topic), 34))}: ${(p.acc ?? 0) < .5 ? 'özet çıkar, 15 kolay soru çöz' : '20 soru çöz, yanlışları not et'}.');
    }
    if (f.mk.left > 0) x.add('${nb('${math.min(30, f.mk.left)} yanlışına')} geri dön, nedenini yaz.');
    final idle = idleSubjects();
    final nv = neverSubjects();
    if (idle.isNotEmpty) {
      x.add('${idle.first.name} için iki oturum ayır.');
    } else if (nv.isNotEmpty) {
      x.add('${nv.first} için ilk oturumu yap.');
    }
    final lastExam = r.exams.isEmpty ? 999 : daysBetween(r.exams.last.date, f.t0);
    if (lastExam >= 14) x.add(r.exams.isEmpty ? 'İlk TYT denemeni çöz: başlangıç noktan belli olsun.' : 'Bir deneme çöz; sonuncusu ${nb('$lastExam gün')} önceydi.');
    if (r.total.ungraded > r.total.questions * .15 && r.total.questions > 0) x.add('Soru girerken doğru ve yanlışı da yaz.');
    if (x.length < 3 && r.spanDays >= 14) x.add('${trWeekdays[f.worstWd]} için küçük hedef: ${nb('45 dk')}.');
    if (x.length < 3) x.add('Her gün en az ${dur(math.max(30, f.minTarget))} masada ol.');
    return x.take(3).toList();
  }

  List<String> _top(List<_Say> x) => ([...x]..sort((a, b) => b.w.compareTo(a.w))).take(3).map((e) => e.text).toList();

  List<SubFacts> idleSubjects() => [for (final s in f.subs) if (s.ls.id != null && s.daysSince(f.now) >= 14) s]..sort((a, b) => b.daysSince(f.now).compareTo(a.daysSince(f.now)));

  List<String> neverSubjects() {
    final seen = {for (final s in f.subs) s.ls.id};
    return [
      for (final e in f.s.curriculum.exams)
        for (final sb in f.s.visibleSubjects(e))
          if (!seen.contains(sb.id)) sb.fullName,
    ];
  }

  // ---------------------------------------------------------------------------
  // 2 · Zaman
  // ---------------------------------------------------------------------------

  String timeLead() {
    final pk = f.peak;
    final a = 'Çalıştığın bir günde ortalama ==${dur(r.avgActive)}== masadasın';
    final b = pk == null ? '' : '; en çok ==${clock(pk.$1)}–${clock(pk.$2)}== arası';
    final wd = r.spanDays >= 14 ? ' ve ${trWeekdays[f.bestWd].toLowerCase()} günleri' : '';
    return '$a$b$wd.';
  }

  String weekComment() {
    if (f.bestWeek < 0) return '';
    final w = r.weeks[f.bestWeek];
    final hit = f.avgWeek / math.max(1, f.weekTarget);
    final s = 'Haftalık hedefin ${dur(f.target)} × 7 = ${hours(f.weekTarget)}. ';
    final m = hit >= 1
        ? 'Son ${f.avgWeeksN} tam haftanın ortalaması ++${hours(f.avgWeek)}++: hedefin üstünde.'
        : (hit >= .7 ? 'Son ${f.avgWeeksN} tam haftanın ortalaması ==${hours(f.avgWeek)}==: hedefin ${pEk(hit, Ek.si)}.' : 'Son ${f.avgWeeksN} tam haftanın ortalaması !!${hours(f.avgWeek)}!!: hedefin ${pEk(hit, Ek.si)}.');
    final b = ' En güçlü haftan ${dm(w.start)} haftası (${hours(w.a.minutes)}).';
    return f.avgWeeksN == 0 ? '${s}Henüz tam geçen bir haftan yok.' : s + m + b;
  }

  String hourComment() {
    final pk = f.peak;
    if (pk == null) return '';
    final total = math.max(1, r.hourMinutes.fold(0, (a, b) => a + b));
    final share = (r.hourMinutes[pk.$1] + r.hourMinutes[(pk.$1 + 1) % 24]) / total;
    final night = [for (final h in const [0, 1, 2, 3, 4]) r.hourMinutes[h]].fold(0, (a, b) => a + b) / total;
    final parts = <String>['Sürenin ==${pEk(share, Ek.si)}== bu iki saatte geçiyor: en zor dersi buraya koy.'];
    final best = bestSlot();
    if (best != null) parts.add('Doğruluğun en yüksek olduğu dilim ise ${best.$1} (${pct(best.$2)}).');
    if (night >= .12) parts.add('Gece yarısından sonra çalıştığın pay ${pct(night)}; uykudan çalınan saat ertesi güne borç yazar.');
    return parts.join(' ');
  }

  /// Gün × saat haritasının yorumu: en sabit saat ve boş duran en kolay yer.
  String rhythmComment() {
    var bd = 0, bh = 0;
    for (var d = 0; d < 7; d++) {
      for (var h = 0; h < 24; h++) {
        if (f.rhythm[d][h] > f.rhythm[bd][bh]) {
          bd = d;
          bh = h;
        }
      }
    }
    double sum(Iterable<int> days, int a, int b) => [for (final d in days) for (var h = a; h < b; h++) f.rhythm[d][h]].fold(0.0, (x, y) => x + y) / days.length;
    final parts = <String>['En sabit randevun ==${trWeekdays[bd]} ${clock(bh)}==: o saatte ortalama ${dur(f.rhythm[bd][bh])} masadasın.'];
    final we = sum(const [5, 6], 8, 12), wk = sum(const [0, 1, 2, 3, 4], 16, 21);
    if (we < 15) {
      parts.add('Hafta sonu sabahı neredeyse boş: kazanması en kolay saatler orada.');
    } else if (wk < 40) {
      parts.add('Hafta içi okul çıkışı zayıf: eve gelince ilk ${nb('45 dakikayı')} sabitle.');
    }
    return parts.join(' ');
  }

  static const slotNames = ['sabah (05–12)', 'öğleden sonra (12–17)', 'akşam (17–21)', 'gece (21–05)'];

  /// En yüksek doğruluğun olduğu dilim: en az iki dilimde 40'ar soru varsa.
  (String, double)? bestSlot() {
    final g = [for (var i = 0; i < 4; i++) if (f.slots[i].gq >= 40) i];
    if (g.length < 2) return null;
    g.sort((a, b) => f.slots[b].acc!.compareTo(f.slots[a].acc!));
    if (f.slots[g.first].acc! - f.slots[g.last].acc! < .03) return null;
    return (slotNames[g.first], f.slots[g.first].acc!);
  }

  String weekdayComment() {
    if (r.spanDays < 14) return 'Gün karşılaştırması için en az iki hafta kayıt gerekli.';
    final b = f.bestWd, w = f.worstWd;
    return '${trWeekdays[b]} önde, ${trWeekdays[w].toLowerCase()} geride. ${trWeekdays[w]} için küçük ama kesin bir iş seç: ${nb('20 soru')} ya da ${nb('bir video')}.';
  }

  // ---------------------------------------------------------------------------
  // 3 · Soru
  // ---------------------------------------------------------------------------

  String questionLead() {
    final t = r.total;
    final acc = t.acc;
    final ph = t.perHour;
    final a = '${nb('${fmtInt(t.questions)} soru')} çözdün';
    if (acc == null) return '$a. Doğru ve yanlış girmediğin için doğruluk hesaplanamadı.';
    final (v, lv) = accVerdict(acc);
    final tone = lv >= 2 ? '++${pct(acc)}++' : (lv == 1 ? '==${pct(acc)}==' : '!!${pct(acc)}!!');
    return '$a${ph == null ? '' : ', saatte ortalama ==${ph.round()}=='}. Genel doğruluğun $tone ~~(${v.toLowerCase()})~~.';
  }

  String segComment() {
    final t = r.total;
    final br = t.blankRate ?? 0;
    final lost = t.gw / 4;
    final parts = <String>['${nb('${fmtInt(t.gq)} sorunun')} neti ==${fmtBigNet(t.gc - lost)}==.'];
    if (t.gw > 0) parts.add('Yanlışlar ${nb('${fmtBigNet(lost)} net')} götürdü.');
    if (br >= .12) {
      parts.add('Her 10 sorunun ${nEk((br * 10).round().clamp(1, 10), Ek.sini)} boş bırakıyorsun: önce bunları çözüp öğren.');
    } else if (t.gw > t.gc * .5) {
      parts.add('Boş bırakmak yerine işaretliyorsun; iki şık eleyemediysen geç.');
    }
    return parts.join(' ');
  }

  String weekQComment() {
    final goal = f.s.settings.weeklyQuestions;
    final parts = <String>[];
    if (goal > 0 && r.pastWeeks > 0) {
      if (r.weeksGoal == 0) {
        final top = r.weeks.take(r.pastWeeks).fold(0, (a, w) => math.max(a, w.a.questions));
        parts.add('${nb('${fmtInt(goal)} soruluk')} haftalık hedefe henüz ulaşmadın; en yaklaştığın hafta ==${nb('${fmtInt(top)} soru')}==.');
      } else {
        parts.add('Biten ${nb('${r.pastWeeks} haftanın')} ==${nEk(r.weeksGoal, Ek.sinde)}== ${nb('${fmtInt(goal)} soru')} hedefini tuttun.');
      }
    }
    if (f.avgWeeksN > 0) parts.add('Son ${nb('${f.avgWeeksN} tam haftanın')} ortalaması ${nb('${fmtInt(f.avgWeekQ)} soru')}.');
    if (r.bestQDay != null) parts.add('Rekor günün ${dLong(r.bestQDay!)}: ${nb('${r.byDay[r.bestQDay!]!.questions} soru')}.');
    return parts.join(' ');
  }

  String accTrendComment(List<double?> v) {
    final p = [for (final x in v) ?x];
    if (p.length < 3) return 'Eğilim için en az üç hafta sonuç girmelisin.';
    final n = math.min(3, p.length ~/ 2);
    final a = p.take(n).fold(0.0, (x, y) => x + y) / n, b = p.skip(p.length - n).fold(0.0, (x, y) => x + y) / n;
    final d = b - a;
    if (d >= .03) return 'Çizgi yukarı: ilk haftalarda ${pct(a)}, son haftalarda ++${pct(b)}++.';
    if (d <= -.03) return 'Çizgi aşağı: ilk haftalarda ${pct(a)}, son haftalarda !!${pct(b)}!!. Zorlaşan konular mı, yorgunluk mu? {{konu|Konulara}} bak.';
    return 'Çizgi yatay: ilk haftalarda ${pct(a)}, son haftalarda ${pct(b)}. Sıçrama için yanlışların nedenini yazmak şart.';
  }

  // ---------------------------------------------------------------------------
  // 4 · Dersler
  // ---------------------------------------------------------------------------

  String subjectsLead() {
    final named = [for (final s in f.subs) if (s.ls.id != null) s];
    if (named.isEmpty) return 'Kayıtlarında ders seçili değil.';
    final top = named.first;
    final share = top.a.minutes / math.max(1, r.total.minutes);
    final g = [for (final s in named) if (s.a.gq >= 30) s]..sort((a, b) => b.a.acc!.compareTo(a.a.acc!));
    final x = 'Kulenin en kalın kitabı ==${top.name}==: sürenin ${pEk(share, Ek.si)}.';
    if (g.length < 2) return x;
    return '$x En isabetli dersin ++${g.first.name} ${pct(g.first.a.acc!)}++, en çok zorlayan !!${g.last.name} ${pct(g.last.a.acc!)}!!.';
  }

  /// Ders kartının yorumu.
  String subjectComment(SubFacts x) {
    final parts = <String>[];
    final acc = x.a.acc;
    final d = x.daysSince(f.now);
    if (d >= 14) {
      parts.add('!!${nb('$d gündür')} açılmadı!!; unutma eğrisi burada çalışıyor.');
    } else if (f.weekly(x) case (final now, final prev) when prev >= 15) {
      final ch = now / prev - 1;
      if (ch >= 1) {
        parts.add('Son 4 haftada süresi ++${nb('${d1(now / prev)} katına')} çıktı++.');
      } else if (ch >= .25) {
        parts.add('Son 4 haftada süresi ++${pct(ch)} arttı++.');
      } else if (ch <= -.25) {
        parts.add('Son 4 haftada süresi !!${pct(-ch)} azaldı!!.');
      } else {
        parts.add('Son 4 haftada temposu aynı.');
      }
    }
    if (x.now28.gq >= 20 && x.prev28.gq >= 20 && (x.now28.acc! - x.prev28.acc!).abs() >= .04) {
      final up = x.now28.acc! > x.prev28.acc!;
      parts.add('Doğruluk ${pEk(x.prev28.acc!, Ek.den)} ${up ? '++' : '!!'}${pEk(x.now28.acc!, Ek.e)}${up ? '++' : '!!'} ${up ? 'çıktı' : 'indi'}.');
    } else if (acc != null && x.a.gq >= 20) {
      parts.add(switch (accVerdict(acc).$2) {
        3 => 'Doğruluk çok iyi: artık zor ve karma sorulara geç.',
        2 => 'Doğruluk iyi: hız ve deneme soruları sırada.',
        1 => 'Doğruluk orta: konu testini yanlış notlarıyla birlikte yürüt.',
        _ => 'Doğruluk düşük: soru sayısından önce konu anlatımı ve kolay testler.',
      });
    } else if (x.a.questions == 0) {
      parts.add('Hiç soru çözmemişsin: izlediğin her videonun ardından ${nb('10 soru')} çöz.');
    } else if (acc == null) {
      parts.add('Sonuçları girmediğin için doğruluk bilinmiyor.');
    }
    return parts.join(' ');
  }

  /// Haftalık ihtiyaç ve tempo cümlesi (tahmini bütçeden).
  String needText(SubFacts x) {
    final b = x.budget;
    if (b == null) return '';
    final lo = f.needMin(b), hi = f.needMax(b), pace = b.recentWeekH;
    final need = nb(fmtRange(lo, hi, 'saat'));
    if (pace <= 0) return 'Haftada $need önerilir; son 4 haftada kayıt yok.';
    final p = nb('${_d1(pace)} saat');
    if (pace < lo) return 'Haftada $need önerilir, sen $p veriyorsun: !!artır!!.';
    if (pace > hi * 1.3) return 'Haftada $need yeter, sen $p veriyorsun: fazlasını geride kalan derse kaydır.';
    return 'Haftada $need önerilir, sen $p veriyorsun: ++yetişiyorsun++.';
  }

  // ---------------------------------------------------------------------------
  // 5 · Konular
  // ---------------------------------------------------------------------------

  String topicsLead() {
    final n = r.topics.length;
    final g = [for (final t in r.topics) if (t.a.gq >= 10) t].length;
    if (n == 0) return 'Kayıtlarında konu seçili değil.';
    final base = '${nb('$n konuya')} dokundun';
    if (g == 0) return '$base. Konu başına en az 10 sorunun sonucu girilince öncelik listesi burada çıkar.';
    final red = f.method.length + f.first.length;
    return '$base; ${nb('$g tanesinde')} yorum yapacak kadar soru var. ++${nb('${f.solid.length + f.easy.length} konu')} sağlam++, !!${nb('$red konu')} ilgi istiyor!!.';
  }

  /// Öncelikli konuda ne yapmalı. Aynı cümle listede iki kez çıkmaz ([used]).
  String priorityDo(Priority p, Set<String> used) {
    final a = p.acc!, t = p.life.a;
    final much = t.minutes >= f.midMinutes && f.midMinutes > 0;
    final ago = p.life.last == null ? 0 : daysBetween(p.life.last!, f.t0);
    final miss = t.gq - t.gc;
    // (kalıp adı, cümle): aynı kalıp listede yinelenmez, hepsi tükenirse ilki döner.
    final x = <(String, String)>[
      if (ago >= 28 && used.where((e) => e.startsWith('ara')).length < 2) ...[
        ('ara1', '${nb('$ago gündür')} açmadın: önce ${nb('10 soruyla')} yokla, takıldığın yerden başla.'),
        ('ara2', '${nb('$ago gün')} ara uzun: eski notunu oku, ertesi gün ${nb('15 soru')} çöz.'),
      ],
      if (p.topic.name.toLowerCase().contains('paragraf')) ...[
        ('par1', 'Her gün ${nb('20 paragraf')}, süre tutarak. Yanlışta soruyu değil, metni yeniden oku.'),
        ('par2', 'Önce soru kökünü oku; iki şıkta kalınca kanıtı metinde parmağınla göster.'),
        ('par3', 'Kaçan ${nb('$miss sorunun')} metinlerini tek cümleyle özetle: asıl eksik burada çıkar.'),
      ] else if (a < .45) ...[
        if (much) ...[
          ('dip1', 'Çok emek, az sonuç: kaynağı değiştir, başka bir anlatımla baştan izle.'),
          ('dip2', 'Aynı yol işlemiyor: çözümlü ${nb('10 örneği')} kapatıp kendin yeniden çöz.'),
          ('dip3', 'Bir üst konuya değil, bir alt konuya bak: eksik parça çoğu zaman orada.'),
        ] else ...[
          ('ilk1', 'Temeli at: konu anlatımı, bir sayfa özet, ${nb('15 kolay soru')}.'),
          ('ilk2', 'Kısa video + ${nb('3 çözümlü örnek')} + ${nb('10 kolay soru')}; test kitabı sonra.'),
          ('ilk3', 'Bir oturum yalnız anlatım, ertesi gün ${nb('15 kolay soru')}.'),
        ],
      ] else if (a < .62) ...[
        if (much) ...[
          ('orta1', 'Yeni soru yerine kaçan ${nb('$miss soruyu')} baştan, süresiz çöz.'),
          ('orta2', 'Yanlışlarını ayır: bilgi, işlem, dikkat. En kalabalık gruptan başla.'),
          ('orta3', 'Az soru, çok inceleme: ${nb('10 soru')} çöz, hepsinin çözümünü oku.'),
          ('orta4', 'Takıldığın soru tipini bul, yalnız o tipten ${nb('15 soru')} çöz.'),
        ] else ...[
          ('az1', '${nb('30 dk')} tekrar, ${nb('20 orta soru')}, her yanlışa bir satır not.'),
          ('az2', 'İki oturum ayır: ilki özet, ikincisi ${nb('25 orta soru')}.'),
          ('az3', '${nb('5 çözümlü örnek')}, ${nb('15 soru')}, bir özet kartı.'),
        ],
      ] else ...[
        ('ust1', 'Az kaldı: süre tutarak ${nb('25 soru')}, sonra karma test.'),
        ('ust2', 'Çıkmış sorulara geç; yanlış kalan kalıbı bul.'),
        ('ust3', 'Hız zamanı: ${nb('20 soruyu')} ${nb('25 dakikada')} bitirmeyi dene.'),
      ],
    ];
    final s = x.firstWhere((e) => !used.contains(e.$1), orElse: () => x.last);
    used.add(s.$1);
    return s.$2;
  }

  /// Verimli gününün tarifi: (simge, malzeme, değer, neden).
  List<(String, String, String, String)> recipe() {
    final out = <(String, String, String, String)>[];
    final pk = f.peak;
    final slot = bestSlot();
    if (pk != null) out.add(('clock', 'Saat', '${clock(pk.$1)}–${clock(pk.$2)}', slot == null ? 'en çok çalıştığın aralık' : 'en çok buradasın; isabet ${slot.$1.split(' (').first} daha iyi'));
    LifeAgg? top(Map<String, LifeAgg> m, void Function(String key) pick) {
      final g = [for (final e in m.entries) if (e.key.isNotEmpty && e.value.gq >= 40) e]..sort((a, b) => b.value.acc!.compareTo(a.value.acc!));
      if (g.length < 2) return null;
      pick(g.first.key);
      return g.first.value;
    }

    var key = '';
    final pl = top(r.byPlace, (x) => key = x);
    if (pl != null) out.add(('map-pin', 'Yer', lifePlaceName(key), 'en yüksek doğruluk: ${pct(pl.acc!)}'));
    final kd = top(r.byKind, (x) => key = x);
    if (kd != null) out.add(('layers', 'Yöntem', lifeKindNames[key] ?? key, 'en yüksek doğruluk: ${pct(kd.acc!)}'));
    if (f.avgSession >= 15) out.add(('timer', 'Oturum', dur((f.avgSession / 5).round() * 5), f.avgSession > 75 ? 'sende bu kadar sürüyor; ortasına 10 dk mola koy' : 'sende işleyen uzunluk; araya 10 dk mola'));
    if (r.spanDays >= 14) out.add(('calendar-days', 'Gün', trWeekdays[f.bestWd], 'ortalama ${dur(f.dayAvg[f.bestWd])}'));
    return out;
  }

  String gaugeText() {
    final g = [...f.gauges]..sort((a, b) => a.v.compareTo(b.v));
    if (g.length < 2) return '';
    return 'En kısa çubuk !!${g.first.name.toLowerCase()}!!: önce onu uzat. En güçlü yanın ++${g.last.name.toLowerCase()}++.';
  }

  // ---------------------------------------------------------------------------
  // 6 · Yanlışlar
  // ---------------------------------------------------------------------------

  String mistakesLead() {
    final m = f.mk;
    if (m.todo == 0) return 'Yanlış ya da boş sorun kayıtlı değil.';
    final p = m.done / m.todo;
    if (m.done == 0) return 'Bekleyen ==${nb('${fmtInt(m.todo)} yanlış ve boş')}== var ve henüz hiçbirine dönmemişsin. Net artışının en ucuz yolu burada.';
    final x = '${nb('${fmtInt(m.todo)} yanlış ve boşun')} ==${nb('${fmtInt(m.done)} tanesine')}== geri dönmüşsün';
    return p >= .6 ? '$x: ++çok iyi bir alışkanlık++.' : '$x. Kalan her soru, sınavda aynı tuzağa bir davet.';
  }

  String reasonText() {
    final k = f.mk.topReason;
    if (k == null) return 'Kontrol ederken neden seçersen (bilgi, işlem, dikkat, süre) hangi hatayı tekrar ettiğin burada görünür.';
    final n = f.mk.reasons[k]!, tot = f.mk.reasonTotal;
    return 'En sık neden ==${mistakeReasons[k]!.toLowerCase()}==: ${pct(n / math.max(1, tot))}. ${mistakeReasonTips[k]}';
  }

  // ---------------------------------------------------------------------------
  // 7 · Denemeler
  // ---------------------------------------------------------------------------

  String examsLead() {
    final a = f.exams('TYT'), b = f.exams('AYT');
    final parts = <String>[];
    for (final (k, e) in [('TYT', a), ('AYT', b)]) {
      if (e.isEmpty) continue;
      if (e.length == 1) {
        parts.add('$k: tek deneme, ==${nb('${fmtNet(e.first.net)} net')}==');
      } else {
        final d = e.last.net - e.first.net;
        parts.add('$k: ${nb('${e.length} denemede')} ${fmtNet(e.first.net)} netten ${d >= 0 ? '++' : '!!'}${nb('${fmtNet(e.last.net)} nete')}${d >= 0 ? '++' : '!!'}');
      }
    }
    return '${parts.join('. ')}.';
  }

  String examComment(List<MockExam> e, String kind) {
    if (e.length < 2) return 'Eğilim için ikinci denemeyi bekliyoruz: aynı hafta içinde, aynı saatte çözmeyi dene.';
    final best = e.reduce((x, y) => x.net >= y.net ? x : y);
    final avg = e.fold(0.0, (x, y) => x + y.net) / e.length;
    final parts = <String>['En iyi ==${fmtNet(best.net)}== (${dm(best.date)}), ortalama ${fmtNet((avg * 4).round() / 4)}.'];
    (String, double)? up, down;
    for (final sec in sectionsFor(kind, f.s.settings.field)) {
      final x = e.first.scores[sec.key], y = e.last.scores[sec.key];
      if (x == null || y == null) continue;
      final d = y.net - x.net;
      if (up == null || d > up.$2) up = (sec.name, d);
      if (down == null || d < down.$2) down = (sec.name, d);
    }
    if (up != null && up.$2 > 0) parts.add('En çok ++${up.$1}++ yükselmiş (+${fmtNet(up.$2)}).');
    if (down != null && down.$2 < 0) {
      parts.add('!!${down.$1}!! gerilemiş (${fmtNet(down.$2).replaceFirst('-', '−')}).');
    } else if (down != null && up != null && down.$1 != up.$1) {
      parts.add(down.$2 == 0 ? '${down.$1} yerinde saymış.' : 'En az oynayan ${down.$1} (+${fmtNet(down.$2)}).');
    }
    return parts.join(' ');
  }

  // ---------------------------------------------------------------------------
  // 8 · Hedef
  // ---------------------------------------------------------------------------

  String goalLead() {
    final d = r.daysToExam;
    if (d <= 0) return 'Sınav tarihi geçmiş; Ayarlar\'dan yeni tarihi gir.';
    final per = (f.win == 0 ? r.avgAll : perDay1).toDouble();
    return 'YKS\'ye ==${nb('${fmtInt(d)} gün')}== var: ${nb('${d ~/ 7} hafta')}. Şu anki temponla o güne kadar yaklaşık ${hours(per * d)} daha çalışırsın.';
  }

  // ---------------------------------------------------------------------------
  // 10 · Gelişim
  // ---------------------------------------------------------------------------

  String growthLead() {
    final g = f.game, n = g.earned.length, left = gameBadges.length - n;
    final x = '==Seviye ${g.level}==, rütben ${g.rank.name}.';
    if (n == 0) return '$x İlk rozetin için bir oturum yeter.';
    return '$x ${nb('$n rozet')} topladın${left > 0 ? ', ${nb('$left rozet')} seni bekliyor' : '; koleksiyon tamam'}.';
  }
}
