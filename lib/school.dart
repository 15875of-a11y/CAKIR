import 'dart:math' as math;

import 'models.dart';
import 'plotter.dart';
import 'state.dart';
import 'util.dart';

SchoolCourse courseOf(AppState s, String name) {
  for (final c in defaultCourses) {
    if (c.name == name) return SchoolCourse(c.name, s.courseHours[name] ?? c.hours, c.subjectId);
  }
  return SchoolCourse(name, s.courseHours[name] ?? 2);
}

/// Kullanıcının notu olan ya da varsayılan tüm dersler.
List<String> courseNames(AppState s) => {
      for (final c in defaultCourses) c.name,
      for (final x in s.schoolExams) x.course,
    }.toList();

class CourseSummary {
  CourseSummary(this.course, this.exams);
  final SchoolCourse course;
  final List<SchoolExam> exams;

  List<SchoolExam> get graded => [for (final x in exams) if (!x.pending) x];
  List<SchoolExam> get pending => [for (final x in exams) if (x.pending) x];

  /// Dönem ortalaması: bütün yazılı ve performans notlarının aritmetik ortalaması.
  double? get average {
    final g = graded;
    if (g.isEmpty) return null;
    return g.fold(0.0, (a, x) => a + x.score!) / g.length;
  }

  /// Kalan sınavlardan her birinde ortalama kaç alınırsa [target] ortalamaya ulaşılır.
  /// null: kalan sınav yok. >100: ulaşılamaz.
  ///
  /// [perf100]: plotter'la yapılan bekleyen performans/projeler 100 sayılır; gereken not
  /// yalnız kalan yazılılara dağıtılır.
  double? needed(double target, {bool perf100 = false}) {
    final perf = perf100 ? pending.where((x) => isPlotterKind(x.kind)).length : 0;
    final p = pending.length - perf;
    if (p == 0) return null;
    final sum = graded.fold(0.0, (a, x) => a + x.score!) + 100.0 * perf;
    return math.max(0, (target * (graded.length + pending.length) - sum) / p);
  }

  bool get hasPendingPerf => pending.any((x) => isPlotterKind(x.kind));
}

List<CourseSummary> termSummaries(AppState s, int term) {
  final byCourse = <String, List<SchoolExam>>{};
  for (final x in s.schoolExams) {
    if (x.term != term) continue;
    byCourse.putIfAbsent(x.course, () => []).add(x);
  }
  final out = [for (final e in byCourse.entries) CourseSummary(courseOf(s, e.key), e.value)];
  final order = [for (final c in defaultCourses) c.name];
  out.sort((a, b) {
    final ia = order.indexOf(a.course.name), ib = order.indexOf(b.course.name);
    return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
  });
  return out;
}

/// Ders saatiyle ağırlıklı dönem ortalaması (notu olan dersler üzerinden).
double? termAverage(AppState s, int term) {
  var sum = 0.0, w = 0;
  for (final c in termSummaries(s, term)) {
    final a = c.average;
    if (a == null) continue;
    sum += a * c.course.hours;
    w += c.course.hours;
  }
  return w == 0 ? null : sum / w;
}

/// Bugünün tarihine göre dönem: Şubat–Ağustos 2. dönem.
int currentTerm() {
  final m = DateTime.now().month;
  return m >= 2 && m <= 8 ? 2 : 1;
}

String fmtScore(double v) => v == v.roundToDouble()
    ? v.round().toString()
    : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '').replaceAll('.', ',');

/// Yaklaşan sınavlar (bugün dahil, [days] gün içinde).
List<SchoolExam> upcomingSchoolExams(AppState s, {int days = 14}) {
  final now = today();
  final until = addDays(now, days);
  return [
    for (final x in s.schoolExams)
      if (x.pending && !dayOf(x.date).isBefore(now) && !dayOf(x.date).isAfter(until)) x,
  ];
}

// ---------------------------------------------------------------------------
// Metinden içe aktarma (e-Okul ekran görüntüsünden hazırlanan metin)
// ---------------------------------------------------------------------------

/// Örnek:
///   #ÇAKIR-OKUL
///   dönem: 1
///   Matematik | Yazılı 1 | 05.11.2026 | 78 | ayt-mat-11-1-1; ayt-mat-11-1-2
///   Fizik | Yazılı 1 | 12.11.2026 | - | ayt-fiz-11-1-1
///   Fizik | Performans 1 | 20.11.2026 | 90
///   > Kazanım adı | 20 | 15        (önceki sınavın kazanım puanı)
///   devamsızlık: özürlü 8; özürsüz 3
///   yılsonu: 9=70,46; 10=70,81
///   "Kimya (4 saat) | …" ders saatini de günceller.
///
/// Devamsızlık, yıl sonu ve ders saati satırları hemen [s]'ye yazılır; sınavlar döndürülür.
List<SchoolExam> parseSchoolText(AppState s, String text) {
  var term = currentTerm();
  final out = <SchoolExam>[];
  var extras = 0;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('>')) {
      final p = [for (final x in line.substring(1).split('|')) x.trim()];
      if (out.isEmpty || p.length < 3) continue;
      final max = double.tryParse(p[1].replaceAll(',', '.')), got = double.tryParse(p[2].replaceAll(',', '.'));
      if (max == null || got == null) continue;
      final x = out.last;
      x.outcomes = [...x.outcomes, Outcome(p[0], max, got, matchOutcomeTopic(s, x.course, p[0]))];
      x.topicIds = {...x.topicIds, for (final o in x.outcomes) ?o.topicId}.toList();
      continue;
    }
    if (!line.contains('|')) {
      final f = fold(line);
      final m = RegExp(r'^donem\s*:\s*(\d)').firstMatch(f);
      if (m != null) term = int.parse(m.group(1)!);
      if (f.startsWith('devamsizlik')) {
        double n(String key) =>
            double.tryParse(RegExp('$key\\D*([\\d.,]+)').firstMatch(f)?.group(1)?.replaceAll(',', '.') ?? '') ?? 0;
        s.setAttendance(n('ozurlu'), n('ozursuz'));
        extras++;
      }
      if (f.startsWith('yilsonu') || f.startsWith('yil sonu')) {
        for (final y in RegExp(r'(\d{1,2})\s*=\s*([\d.,]+)').allMatches(f)) {
          s.setYearAverage(int.parse(y.group(1)!), double.parse(y.group(2)!.replaceAll(',', '.')));
          extras++;
        }
      }
      continue;
    }
    final parts = [for (final p in line.split('|')) p.trim()];
    if (parts.length < 2) continue;
    final hm = RegExp(r'\((\d+)\s*saat\)', caseSensitive: false).firstMatch(parts[0]);
    final course = _matchCourse(s, parts[0].replaceAll(RegExp(r'\(.*?\)'), '').trim());
    if (hm != null) s.setCourseHours(course, int.parse(hm.group(1)!));
    final km = RegExp(r'^(\D+?)\s*(\d+)?$').firstMatch(parts[1]);
    var kind = 'Yazılı';
    var no = 1;
    if (km != null) {
      final k = fold(km.group(1)!.trim());
      kind = schoolExamKinds.firstWhere((x) => fold(x).startsWith(k) || k.startsWith(fold(x)), orElse: () => 'Yazılı');
      no = int.tryParse(km.group(2) ?? '1') ?? 1;
    }
    final date = parts.length > 2 ? _date(parts[2]) : null;
    final score = parts.length > 3 ? double.tryParse(parts[3].replaceAll(',', '.')) : null;
    final topics = parts.length > 4
        ? [
            for (final t in parts[4].split(RegExp(r'[;,]')))
              if (s.curriculum.topicById[t.trim()] != null) t.trim(),
          ]
        : <String>[];
    out.add(SchoolExam(
      id: newId(),
      course: course,
      term: term,
      kind: kind,
      no: no,
      date: date ?? DateTime.now(),
      score: score?.clamp(0, 100).toDouble(),
      topicIds: topics,
    ));
  }
  if (out.isEmpty && extras == 0) throw const FormatException('Hiçbir sınav satırı okunamadı. Satırlar "Ders | Yazılı 1 | tarih | not" biçiminde olmalı.');
  return out;
}

String _matchCourse(AppState s, String name) => matchCourse(s, name);

/// e-Okul / OYS ders adını uygulamadaki ders adına çevirir ("Seçmeli Kimya" → "Kimya").
String matchCourse(AppState s, String name) {
  final f = fold(name).replaceFirst(RegExp(r'^secmeli\s+'), '').trim();
  if (f.contains('yabanci') || f.contains('ingilizce')) return 'Yabancı Dil';
  if (f.contains('sanat')) return 'Sanat Eğitimi';
  for (final c in courseNames(s)) {
    final fc = fold(c);
    if (fc == f || fc.startsWith(f) || f.startsWith(fc)) return c;
  }
  if (f.contains('edebiyat')) return 'Türk Dili ve Edebiyatı';
  if (f.contains('din')) return 'Din Kültürü ve Ahlak Bilgisi';
  if (f.contains('beden')) return 'Beden Eğitimi ve Spor';
  return name.replaceFirst(RegExp(r'^Seçmeli\s+', caseSensitive: false), '');
}

// ---------------------------------------------------------------------------
// Kazanım → konu eşleme
// ---------------------------------------------------------------------------

const _stop = {
  'ilgili', 'iliskin', 'yonelik', 'arasindaki', 'kullanarak', 'olarak', 'acisindan', 'icin', 'hakkinda',
  'temelinde', 'icerisinde', 'ortaya', 'koyabilme', 'yapabilme', 'edebilme', 'anlayabilme', 'olusturabilme',
  'yorumlayabilme', 'degerlendirebilme', 'siniflandirabilme', 'yurutebilme', 'tumevarimsal', 'akil',
  'muhakeme', 'calisabilme', 'tartisabilme', 'verebilme', 'karar', 'sonuc', 'metinlerde', 'metinleri',
  'kavramlari', 'uygulayabilme', 'basvurabilme', 'cozumleyebilme', 'aciklamak', 'kanit', 'tahmin',
  'verileri', 'verilerin', 'veri', 'soru', 'problemleri', 'felsefi', 'dusunce', 'hareket', 'hareketi', 'yapan',
};

Iterable<String> _stems(String text) => fold(text)
    .split(RegExp(r"[^a-z0-9]+"))
    .where((w) => w.length >= 4 && !_stop.contains(w))
    .map((w) => w.substring(0, 4));

/// Kazanım metnini dersin 11. sınıf konularından en iyi eşleşene bağlar (yoksa null).
String? matchOutcomeTopic(AppState s, String course, String outcome) {
  final sub = courseOf(s, course).subjectId;
  if (sub == null) return null;
  Subject? subject;
  for (final e in s.curriculum.exams) {
    for (final x in e.subjects) {
      if (x.id == sub) subject = x;
    }
  }
  if (subject == null) return null;
  final words = _stems(outcome).toSet();
  String? best;
  var bestScore = 0.0;
  for (final t in subject.topics) {
    if (!t.id.contains('-11-')) continue;
    final tw = _stems(t.name).toSet();
    if (tw.isEmpty) continue;
    final hit = tw.where(words.contains).length;
    final score = hit / tw.length;
    if (hit > 0 && score > bestScore) {
      best = t.id;
      bestScore = score;
    }
  }
  return bestScore >= 0.33 ? best : null;
}

/// Bütün okul sınavlarındaki zayıf kazanımlar (başarı < [limit]).
List<({SchoolExam exam, Outcome outcome})> weakOutcomes(AppState s, {double limit = 0.6}) {
  final out = [
    for (final x in s.schoolExams)
      for (final o in x.outcomes)
        if (o.ratio < limit) (exam: x, outcome: o),
  ];
  out.sort((a, b) => a.outcome.ratio.compareTo(b.outcome.ratio));
  return out;
}

// ---------------------------------------------------------------------------
// Diploma notu / OBP ve devamsızlık
// ---------------------------------------------------------------------------

/// Bu yılın (11. sınıf) ortalaması: girilen dönemlerin ortalaması.
double? currentYearAverage(AppState s) {
  final t = [for (final x in [termAverage(s, 1), termAverage(s, 2)]) ?x];
  return t.isEmpty ? null : t.reduce((a, b) => a + b) / t.length;
}

class DiplomaEstimate {
  DiplomaEstimate(this.years, this.assumed12);
  final Map<int, double> years;
  final bool assumed12;
  double get diploma => years.values.reduce((a, b) => a + b) / years.length;
  double get obp => diploma * 5;

  /// Yerleştirme puanına katkı (OBP × 0,12).
  double get yksPoints => obp * 0.12;
}

/// 9, 10 kayıtlı; 11 bu yılın notlarından; 12 girilmediyse 11 ile aynı varsayılır.
DiplomaEstimate? diplomaEstimate(AppState s, {double? future}) {
  final y = <int, double>{
    for (final e in s.yearAverages.entries)
      if (e.key >= 9 && e.key <= 12) e.key: e.value,
  };
  final cur = currentYearAverage(s);
  if (cur != null && !y.containsKey(11)) y[11] = cur;
  if (future != null) y[11] = future;
  if (y.isEmpty) return null;
  var assumed = false;
  if (!y.containsKey(12) && y.containsKey(11)) {
    y[12] = future ?? y[11]!;
    assumed = true;
  }
  return DiplomaEstimate(y, assumed);
}

/// MEB sınırları: özürsüz 10 gün, toplam 30 gün.
const absentUnexcusedLimit = 10.0;
const absentTotalLimit = 30.0;

DateTime? _date(String v) {
  final iso = DateTime.tryParse(v);
  if (iso != null) return iso;
  final m = RegExp(r'(\d{1,2})[./](\d{1,2})[./](\d{4})').firstMatch(v);
  if (m == null) return null;
  return DateTime(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
}
