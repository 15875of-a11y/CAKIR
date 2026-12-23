import 'dart:math' as math;

import 'goal.dart';
import 'models.dart';
import 'state.dart';
import 'util.dart';

// ---------------------------------------------------------------------------
// Bölüm seviyesi ve kaynak önerisi
// ---------------------------------------------------------------------------

enum SectionLevel { base, mid, good, top }

String levelName(SectionLevel l) => switch (l) {
      SectionLevel.base => 'Temel eksik',
      SectionLevel.mid => 'Orta',
      SectionLevel.good => 'İyi',
      SectionLevel.top => 'Çok iyi',
    };

SectionLevel levelOf(double ratio) => ratio < 0.35
    ? SectionLevel.base
    : ratio < 0.6
        ? SectionLevel.mid
        : ratio < 0.8
            ? SectionLevel.good
            : SectionLevel.top;

/// Seviyeye göre ne tür kaynak alınmalı / kullanılmalı.
String resourceFor(SectionLevel l) => switch (l) {
      SectionLevel.base =>
        'Konu anlatımlı kitap + başlangıç seviyesi soru bankası. Bu derste şimdilik deneme yerine konu kapat.',
      SectionLevel.mid =>
        'Orta seviye soru bankası. Eksik konuları kapatırken haftada 1 branş denemesi çöz.',
      SectionLevel.good =>
        'Zor seviye soru bankası ve ÖSYM çıkmış sorular. Haftada 2 branş denemesi.',
      SectionLevel.top =>
        'Branş denemesi ve süre çalışması. Yeni kaynak yerine yanlış defteri ve tekrar.',
    };

// ---------------------------------------------------------------------------
// Deneme analizi
// ---------------------------------------------------------------------------

class SectionResult {
  SectionResult(this.section, this.total, this.correct, this.wrong);
  final ExamSection section;
  final int total;
  final int correct;
  final int wrong;
  int get blank => math.max(0, total - correct - wrong);
  double get net => correct - wrong / 4;
  double get ratio => total == 0 ? 0 : net / total;
  SectionLevel get level => levelOf(ratio);
}

class GapTopic {
  GapTopic(this.topic, this.count, this.hours, this.done);
  final Topic topic;

  /// Kaçırılan soru sayısı.
  final int count;

  /// Kapatmak için tahmini çalışma süresi (saat).
  final double hours;
  final bool done;

  /// Konu kapanınca benzer bir denemede tahmini net kazancı: kaçanların çoğu (~%80) düzelir,
  /// yanlıştan doğruya geçiş D−Y/4 etkisiyle biraz daha fazla getirir.
  double get netGain => count * 0.9;
}

class ExamAnalysis {
  ExamAnalysis({
    required this.exam,
    required this.sections,
    required this.gaps,
    required this.totalHours,
    required this.totalGain,
    required this.comments,
    required this.prevNet,
    required this.daysToClose,
    required this.dailyFocusMinutes,
  });

  final MockExam exam;
  final List<SectionResult> sections;
  final List<GapTopic> gaps;
  final double totalHours;
  final double totalGain;
  final List<String> comments;
  final double? prevNet;
  final int daysToClose;
  final int dailyFocusMinutes;

  int get total => sections.fold(0, (a, s) => a + s.total);
  int get blank => sections.fold(0, (a, s) => a + s.blank);
}

/// Bir konuyu kapatmak için kalan tahmini süre (saat).
double hoursToClose(AppState s, Topic t) {
  final st = s.statsOf(t.id);
  if (s.statusOf(t.id) == TopicStatus.done) {
    // Bitmiş ama denemede kaçmış: özet tekrarı + 20-30 karma soru.
    return 1.0;
  }
  final tm = s.targetMinutes(t);
  final tq = s.targetQuestions(t);
  final leftMin = math.max(0, tm - st.minutes);
  final leftQ = math.max(0, tq - st.questions);
  // Soru başına ~1,5 dk
  return math.max(0.5, (leftMin + leftQ * 1.5) / 60);
}

/// Eksik kapatmaya günlük sürenin ne kadarı ayrılmalı.
const gapShare = 0.4;

ExamAnalysis analyzeExam(AppState s, MockExam exam) {
  final secs = [
    for (final sec in sectionsFor(exam.kind, s.settings.field))
      if (exam.scores[sec.key] != null)
        SectionResult(sec, exam.countOf(sec), exam.scores[sec.key]!.correct, exam.scores[sec.key]!.wrong),
  ];

  final gaps = <GapTopic>[];
  for (final e in exam.missed.entries) {
    final t = s.curriculum.topicById[e.key];
    if (t == null) continue;
    gaps.add(GapTopic(t, e.value, hoursToClose(s, t), s.statusOf(t.id) == TopicStatus.done));
  }
  // Önce kaçan soru sayısı çok olan, sonra kapatması kolay olan.
  gaps.sort((a, b) {
    final c = b.count.compareTo(a.count);
    return c != 0 ? c : a.hours.compareTo(b.hours);
  });
  final hours = gaps.fold(0.0, (a, g) => a + g.hours);
  final gain = gaps.fold(0.0, (a, g) => a + g.netGain);
  final focus = math.max(30, (s.settings.dailyMinutes * gapShare).round());
  final days = hours == 0 ? 0 : (hours * 60 / focus).ceil();

  final same = [...s.examsOf(exam.kind).where((m) => m.id != exam.id && m.date.isBefore(exam.date))]
    ..sort((a, b) => b.date.compareTo(a.date));
  final prev = same.isEmpty ? null : same.first.net;

  return ExamAnalysis(
    exam: exam,
    sections: secs,
    gaps: gaps,
    totalHours: hours,
    totalGain: gain,
    comments: _comments(s, exam, secs, gaps, prev, hours, gain, days, focus),
    prevNet: prev,
    daysToClose: days,
    dailyFocusMinutes: focus,
  );
}

String _n(double v) => fmtNet(v);

List<String> _comments(
  AppState s,
  MockExam exam,
  List<SectionResult> secs,
  List<GapTopic> gaps,
  double? prev,
  double hours,
  double gain,
  int days,
  int focus,
) {
  final out = <String>[];
  if (secs.isEmpty) return ['Bu denemeye henüz bölüm sonucu girilmemiş.'];

  final total = secs.fold(0, (a, x) => a + x.total);
  final ratio = exam.net / math.max(1, total);
  out.add('Toplam ${_n(exam.net)} net, soruların yüzde ${(ratio * 100).round()} kadarı. '
      'Genel seviye: ${levelName(levelOf(ratio)).toLowerCase()}.');

  if (prev != null) {
    final d = exam.net - prev;
    out.add(d >= 0
        ? 'Bir önceki ${exam.kind} denemesine göre +${_n(d)} net; doğru yoldasın.'
        : 'Bir önceki ${exam.kind} denemesine göre ${_n(d)} net. Tek denemeye takılma; '
            'eğilimi en az 3 denemede değerlendir.');
  }

  final sorted = [...secs]..sort((a, b) => b.ratio.compareTo(a.ratio));
  if (sorted.length > 1) {
    out.add('En güçlü bölüm ${sorted.first.section.name} (${_n(sorted.first.net)}/${sorted.first.total}), '
        'en zayıf bölüm ${sorted.last.section.name} (${_n(sorted.last.net)}/${sorted.last.total}). '
        'Netini en hızlı artıracak yer en zayıf bölüm.');
  }

  final c = secs.fold(0, (a, x) => a + x.correct);
  final w = secs.fold(0, (a, x) => a + x.wrong);
  final b = secs.fold(0, (a, x) => a + x.blank);
  if (c + w > 0 && w / (c + w) > 0.3) {
    out.add('Cevapladığın soruların yüzde ${(w / (c + w) * 100).round()} kadarı yanlış. '
        '4 yanlış 1 doğruyu götürüyor: emin olmadığın soruları eleme yapamıyorsan boş bırak.');
  }
  if (total > 0 && b / total > 0.3) {
    out.add('$b soru boş kaldı. Konu bilmediğin için mi yoksa süre yetmediği için mi? '
        'Süre yetmediyse turlama tekniği dene: önce emin olduklarını çöz, sonra dön.');
  }

  if (gaps.isEmpty) {
    out.add('Yanlış ve boş yaptığın konuları işaretlersen hangi konuları kaç saatte '
        'kapatabileceğini ve kaç net kazanacağını hesaplarım.');
  } else {
    out.add('İşaretlediğin ${gaps.length} konuyu kapatmak yaklaşık ${hours.toStringAsFixed(1).replaceAll('.', ',')} saat sürer. '
        'Günde $focus dakikayı eksiklere ayırırsan $days günde biter ve bir sonraki denemede '
        'yaklaşık +${_n(gain)} net bekleyebilirsin.');
    final undone = gaps.where((g) => !g.done).length;
    if (undone > 0) {
      out.add('Bu konulardan $undone tanesini henüz bitirmemişsin; bu yanlışlar beklenen. '
          'Önce bitmiş ama kaçan konuları tekrar et, onlar daha hızlı kapanır.');
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Son denemelerin eksik haritası
// ---------------------------------------------------------------------------

class GapMapItem {
  GapMapItem(this.topic, this.count, this.exams, this.hours, this.done);
  final Topic topic;
  final int count;
  final int exams;
  final double hours;
  final bool done;
}

/// Son [lastN] denemede işaretlenen eksik konular, en çok kaçandan aza.
List<GapMapItem> gapMap(AppState s, {int lastN = 5}) {
  final list = [...s.mockExams]..sort((a, b) => b.date.compareTo(a.date));
  final counts = <String, int>{};
  final seen = <String, int>{};
  for (final m in list.take(lastN)) {
    for (final e in m.missed.entries) {
      counts[e.key] = (counts[e.key] ?? 0) + e.value;
      seen[e.key] = (seen[e.key] ?? 0) + 1;
    }
  }
  final out = <GapMapItem>[];
  for (final e in counts.entries) {
    final t = s.curriculum.topicById[e.key];
    if (t == null) continue;
    out.add(GapMapItem(t, e.value, seen[e.key]!, hoursToClose(s, t), s.statusOf(t.id) == TopicStatus.done));
  }
  out.sort((a, b) {
    final c = b.count.compareTo(a.count);
    return c != 0 ? c : b.exams.compareTo(a.exams);
  });
  return out;
}

/// Eksik konuları önümüzdeki günlere dağıtır (günde en fazla [perDay] konu).
int scheduleGaps(AppState s, List<Topic> topics, {int perDay = 2}) {
  var day = today();
  var placed = 0, n = 0;
  final cap = s.hourTargets.target;
  int used(DateTime d) => s.tasksOn(d).where((t) => !t.done).fold<int>(0, (a, t) => a + t.minutes);
  final planned = {for (final t in s.tasks) if (!t.done) ...t.topicIds};
  for (final t in topics) {
    if (planned.contains(t.id)) continue;
    final done = s.statusOf(t.id) == TopicStatus.done;
    final h = hoursToClose(s, t);
    final mins = math.min(90, math.max(30, (h * 60).round()));
    // O günün saat hedefi dolduysa ertesi güne geç (günü 12 saate şişirme).
    var guard = 0;
    while (used(day) + mins > cap && used(day) > 0 && guard++ < 60) {
      day = addDays(day, 1);
      n = 0;
    }
    s.addTask(PlanTask(
      id: newId(),
      date: day,
      kind: done ? TaskKind.review : TaskKind.study,
      title: 'Deneme eksiği: ${t.name}',
      subtitle: done ? 'Özet tekrar + 25 karma soru' : 'Konuyu kapat',
      subjectId: t.subject.id,
      topicIds: [t.id],
      minutes: mins,
      questions: done ? 25 : math.min(40, s.targetQuestions(t)),
      auto: false,
    ));
    placed++;
    n++;
    if (n >= perDay) {
      n = 0;
      day = addDays(day, 1);
    }
  }
  return placed;
}

// ---------------------------------------------------------------------------
// Metinden deneme içe aktarma
// ---------------------------------------------------------------------------

/// Örnek:
///   #ÇAKIR-DENEME
///   ad: 345 TYT-3
///   sinav: TYT
///   tarih: 2026-12-06
///   Türkçe: 40 soru 28 D 7 Y
///   Temel Matematik: 40 soru 18 D 9 Y
///   eksik: tyt-mat-9-1-1 x2; tyt-tur-t-1-3
/// [kind]: denemenin ekleneceği bölüm (TYT/AYT). Verilirse metindeki "sinav:" satırının önüne geçer.
/// Okunamayan bölüm satırları [skipped] listesine yazılır.
MockExam parseExamText(AppState s, String text, {String? kind, List<String>? skipped}) {
  final forced = kind;
  String? name;
  DateTime? date;
  final scores = <String, Score>{};
  final sub = <String, Score>{};
  final missed = <String, int>{};
  final pending = <(String, int, int, int?)>[];

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final i = line.indexOf(':');
    if (i < 0) continue;
    final key = fold(line.substring(0, i).trim());
    final val = line.substring(i + 1).trim();
    if (key == 'ad') {
      name = val;
    } else if (key == 'sinav' || key == 'tur' && (val.toUpperCase() == 'TYT' || val.toUpperCase() == 'AYT')) {
      kind = RegExp('AYT|TYT').firstMatch(val.toUpperCase())?.group(0) ?? kind;
    } else if (key == 'tarih' && !RegExp(r'\d+\s*[DY]\b', caseSensitive: false).hasMatch(val)) {
      // "Tarih: 5 soru 2 D 3 Y" sınav tarihi değil, Tarih alt testi.
      date = DateTime.tryParse(val) ?? _trDate(val) ?? date;
    } else if (key == 'eksik') {
      for (final part in val.split(RegExp(r'[;,]'))) {
        final m = RegExp(r'^\s*([\w\-]+)(?:\s*x\s*(\d+))?\s*$').firstMatch(part);
        if (m == null) continue;
        final id = s.curriculum.resolveTopicId(m.group(1)!);
        if (id == null) continue;
        missed[id] = (missed[id] ?? 0) + int.parse(m.group(2) ?? '1');
      }
    } else {
      final d = RegExp(r'(\d+)\s*D\b', caseSensitive: false).firstMatch(val);
      final y = RegExp(r'(\d+)\s*Y\b', caseSensitive: false).firstMatch(val);
      if (d == null && y == null) continue;
      final q = RegExp(r'(\d+)\s*soru', caseSensitive: false).firstMatch(val);
      pending.add((key, int.parse(d?.group(1) ?? '0'), int.parse(y?.group(1) ?? '0'),
          q == null ? null : int.parse(q.group(1)!)));
    }
  }
  if (forced != null) kind = forced;
  if (kind == null) throw const FormatException('"sinav: TYT" ya da "sinav: AYT" satırı bulunamadı.');
  final secs = kind == 'TYT' ? tytSections : aytSections;
  for (final (key0, c, w, q) in pending) {
    ExamSection? sec;
    // "Temel Matematik" AYT'de "Matematik"; "AYT-Matematik" → "matematik".
    final key = key0.replaceFirst(RegExp(r'^(?:tyt|ayt)[\s\-]*'), '').replaceFirst(kind == 'AYT' ? RegExp(r'^temel\s+') : RegExp(r'^$'), '');
    for (final x in secs) {
      final fn = fold(x.name);
      if (x.key == key || fn == key || fn.startsWith(key) || key.startsWith(fn.split(' ').first)) {
        sec = x;
        break;
      }
    }
    if (sec == null) {
      final sb = kind == 'TYT' ? _tytSub(key) : null;
      if (sb != null) {
        sub[sb] = Score(c, w, q ?? _tytSubCount[sb]);
      } else {
        skipped?.add(key0);
      }
      continue;
    }
    scores[sec.key] = Score(c, w, q == null || q == sec.count ? null : q);
  }
  // Bölüm satırı yoksa alt testlerden toplanır (Fizik+Kimya+Biyoloji → Fen).
  if (kind == 'TYT') {
    for (final x in secs) {
      final ids = sectionSubjects['TYT']![x.key]!;
      final parts = [for (final id in ids) if (sub[id] != null) sub[id]!];
      if (scores[x.key] != null || parts.isEmpty) continue;
      final t = parts.fold(0, (a, p) => a + (p.total ?? 0));
      scores[x.key] = Score(parts.fold(0, (a, p) => a + p.correct), parts.fold(0, (a, p) => a + p.wrong),
          parts.length == ids.length && t != x.count ? t : null);
    }
  }
  if (scores.isEmpty) {
    throw FormatException(
      kind == 'AYT'
          ? 'AYT için hiçbir ders okunamadı. AYT\'de dersleri ayrı yaz: "Matematik: …", "Fizik: …", "Kimya: …", "Biyoloji: …".'
          : 'TYT için hiçbir bölüm okunamadı. "Türkçe", "Sosyal Bilimler", "Temel Matematik", "Fen Bilimleri" yaz.',
    );
  }
  return MockExam(
    id: newId(),
    date: date ?? DateTime.now(),
    kind: kind,
    name: name ?? '',
    scores: scores,
    missed: missed,
    sub: sub,
  );
}

const _tytSubCount = {'tyt-tar': 5, 'tyt-cog': 5, 'tyt-fel': 5, 'tyt-din': 5, 'tyt-fiz': 7, 'tyt-kim': 7, 'tyt-biy': 6};

/// TYT alt test adı → ders id ("Din Kültürü", "Coğrafya", "Fizik"…).
String? _tytSub(String key) {
  const names = {
    'tarih': 'tyt-tar', 'cografya': 'tyt-cog', 'felsefe': 'tyt-fel', 'din': 'tyt-din',
    'fizik': 'tyt-fiz', 'kimya': 'tyt-kim', 'biyoloji': 'tyt-biy',
  };
  for (final e in names.entries) {
    if (key.startsWith(e.key)) return e.value;
  }
  return null;
}

DateTime? _trDate(String v) {
  final m = RegExp(r'(\d{1,2})[./](\d{1,2})[./](\d{4})').firstMatch(v);
  if (m == null) return null;
  return DateTime(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
}

// ---------------------------------------------------------------------------
// Denemeleri kıyasla: sert uyarılar
// ---------------------------------------------------------------------------

enum WarnLevel { harsh, warn, good }

/// Uyarının türü: ekranda aynı türdekiler tek satırda toplanır.
enum WarnGroup { noAnalysis, repeatIdle, repeatStudied, idle, fresh, studying, closed, recovered }

class ExamWarning {
  const ExamWarning(this.level, this.text, {this.topicId, this.group = WarnGroup.fresh, this.count = 0, this.days = 0});
  final WarnLevel level;
  final String text;
  final String? topicId;
  final WarnGroup group;

  /// Bu denemede kaçan soru; dokunulmayan günler.
  final int count, days;
}

/// [a, b) arasında bir konuya yapılan çalışma.
({int minutes, int questions}) studyBetween(AppState s, String topicId, DateTime a, DateTime b) {
  var m = 0, q = 0;
  for (final l in s.logs) {
    if (l.topicId != topicId || l.date.isBefore(a) || !l.date.isBefore(b)) continue;
    m += l.minutes;
    q += l.questions;
  }
  return (minutes: m, questions: q);
}

/// Bu denemeyi öncesi ve sonrasıyla kıyaslar: aynı konuyu yine kaçırdıysan, arada
/// çalışmadıysan, analizi yapmadıysan açık açık söyler. Sert olanlar önce.
List<ExamWarning> examWarnings(AppState s, MockExam exam, {DateTime? now}) {
  final t0 = now ?? DateTime.now();
  final all = [...s.mockExams]..sort((a, b) => a.date.compareTo(b.date));
  final before = [for (final m in all) if (m.id != exam.id && m.date.isBefore(exam.date)) m];
  final after = [for (final m in all) if (m.id != exam.id && m.date.isAfter(exam.date)) m];
  final next = after.isEmpty ? null : after.first;
  final out = <ExamWarning>[];
  String name(String id) => s.curriculum.topicById[id]?.name ?? id;
  final examDay = DateTime(exam.date.year, exam.date.month, exam.date.day);
  final afterExam = examDay.add(const Duration(days: 1));

  final asked = exam.scores.entries.fold<int>(0, (a, e) {
    final sec = (exam.kind == 'TYT' ? tytSections : aytSections).where((x) => x.key == e.key).firstOrNull;
    return a + (e.value.total ?? sec?.count ?? 0);
  });
  final lost = asked - exam.correct;
  if (exam.missed.isEmpty && lost > 0) {
    out.add(ExamWarning(
      WarnLevel.harsh,
      'Bu denemenin analizini yapmamışsın. $lost soru kaçmış ama hangi konulardan olduğunu işaretlememişsin. '
      'Analizsiz deneme boşa çözülmüş denemedir: Düzenle\'ye gir, yanlış ve boşlarının konularını işaretle.',
      group: WarnGroup.noAnalysis,
      count: lost,
    ));
  }

  final ids = exam.missed.keys.toList()..sort((a, b) => exam.missed[b]!.compareTo(exam.missed[a]!));
  for (final t in ids) {
    final n = exam.missed[t]!;
    final done = s.statusOf(t) == TopicStatus.done;
    final earlier = before.reversed.where((m) => m.missed.containsKey(t)).toList();
    final later = after.where((m) => m.missed.containsKey(t)).toList();
    final since = studyBetween(s, t, afterExam, next?.date ?? t0);
    final days = t0.difference(examDay).inDays;
    final tail = [
      if (later.isNotEmpty) 'Sonraki denemede (${fmtDateShort(later.first.date)}) de yapamadın.',
      if (!done) 'Konuyu hâlâ tamamlamamışsın.',
    ].join(' ');

    if (earlier.isNotEmpty) {
      final p = earlier.first;
      final mid = studyBetween(s, t, p.date.add(const Duration(days: 1)), exam.date);
      final times = earlier.length + 1 + later.length;
      if (mid.minutes == 0 && mid.questions == 0) {
        out.add(ExamWarning(
          WarnLevel.harsh,
          '${name(t)}: ${fmtDateShort(p.date)} denemesinde yapamadın, burada da yapamadın ($n soru). '
          'İki deneme arasında bu konuya bir dakika bile çalışmamışsın. $times. kez kaçıyor, bu tesadüf değil. $tail',
          topicId: t,
          group: WarnGroup.repeatIdle,
          count: n,
        ));
      } else {
        out.add(ExamWarning(
          WarnLevel.warn,
          '${name(t)}: arada ${[if (mid.minutes > 0) fmtMinutes(mid.minutes), if (mid.questions > 0) '${mid.questions} soru'].join(', ')} '
          'çalışmışsın ama yine $n soru kaçtı. Yetmemiş: konuyu tekrar et, en az 40 soru çöz. $tail',
          topicId: t,
          group: WarnGroup.repeatStudied,
          count: n,
        ));
      }
      continue;
    }
    if (since.minutes == 0 && since.questions == 0 && days >= 3) {
      out.add(ExamWarning(
        WarnLevel.harsh,
        '${name(t)}: bu denemede $n soru kaçırdın ve $days gündür bu konuya hiç dokunmamışsın. Eksik hâlâ duruyor. $tail',
        topicId: t,
        group: WarnGroup.idle,
        count: n,
        days: days,
      ));
    } else if (since.minutes == 0 && since.questions == 0) {
      out.add(ExamWarning(WarnLevel.warn, '${name(t)}: $n soru kaçtı. Bu hafta kapatmazsan bir sonraki denemede yine gider. $tail',
          topicId: t, group: WarnGroup.fresh, count: n));
    } else if (!done || later.isNotEmpty) {
      out.add(ExamWarning(
        later.isNotEmpty ? WarnLevel.harsh : WarnLevel.warn,
        '${name(t)}: denemeden sonra ${[if (since.minutes > 0) fmtMinutes(since.minutes), if (since.questions > 0) '${since.questions} soru'].join(', ')} '
        'çalıştın, iyi. $tail',
        topicId: t,
        group: WarnGroup.studying,
        count: n,
      ));
    } else {
      out.add(ExamWarning(WarnLevel.good, '${name(t)}: denemeden sonra çalışıp bitirmişsin. Böyle devam.',
          topicId: t, group: WarnGroup.closed, count: n));
    }
  }

  // Önceki aynı tür denemede kaçıp bu sefer kaçmayanlar.
  final prevSame = before.reversed.where((m) => m.kind == exam.kind && m.missed.isNotEmpty).firstOrNull;
  if (prevSame != null && exam.missed.isNotEmpty) {
    for (final t in prevSame.missed.keys) {
      if (exam.missed.containsKey(t)) continue;
      out.add(ExamWarning(WarnLevel.good, '${name(t)}: ${fmtDateShort(prevSame.date)} denemesinde kaçmıştı, bu sefer kaçmadı. Toparlamışsın.',
          topicId: t, group: WarnGroup.recovered));
    }
  }
  out.sort((a, b) => a.level.index.compareTo(b.level.index));
  return out;
}

// ---------------------------------------------------------------------------
// Eksikleri kapatınca: tam sınav ölçeğinde net, puan, sıralama
// ---------------------------------------------------------------------------

/// YKS'de dersin soru sayısı.
const _yksQuestions = {
  'tyt-tur': 40, 'tyt-mat': 40, 'tyt-fiz': 7, 'tyt-kim': 7, 'tyt-biy': 6,
  'tyt-tar': 5, 'tyt-cog': 5, 'tyt-fel': 5, 'tyt-din': 5,
  'ayt-mat': 40, 'ayt-fiz': 14, 'ayt-kim': 13, 'ayt-biy': 13, 'ayt-edb': 24,
  'ayt-tar': 21, 'ayt-cog': 17, 'ayt-fel': 12, 'ayt-din': 6,
};

/// Konu kapanınca gerçek YKS'de beklenen net: o dersten konu başına düşen soru
/// (en fazla 2), kaçırdığın kadarıyla sınırlı, ~%90'ı düzelir.
double yksGainOf(AppState s, GapTopic g) {
  final sb = g.topic.unit.subject;
  final q = _yksQuestions[sb.id] ?? 0;
  final n = math.max(1, sb.topics.length);
  final per = math.min(2.0, q / n);
  return math.min(g.count.toDouble(), per) * 0.9;
}

class GapStep {
  GapStep(this.gap, this.hours, this.gain, this.rank, this.score);
  final GapTopic gap;

  /// Bu adıma kadar (dahil) toplam süre ve gerçek YKS'de net.
  final double hours, gain;
  final int rank;
  final double score;
}

class GapProjection {
  GapProjection({
    required this.type,
    required this.scale,
    required this.tytNow,
    required this.aytNow,
    required this.tytAfter,
    required this.aytAfter,
    required this.now,
    required this.after,
    required this.steps,
    required this.otherNote,
    this.goalRank,
    this.goalNeed,
  });
  final String type;

  /// Denemenin tam sınava oranı (60 soruluk AYT → 80/60).
  final double scale;
  final double tytNow, aytNow, tytAfter, aytAfter;
  final ({int rank, double score}) now, after;
  final List<GapStep> steps;

  /// Diğer oturum nereden alındı.
  final String otherNote;
  final int? goalRank;

  /// Hedef için eksikler kapandıktan sonra hâlâ gereken net (TYT, AYT).
  final (double, double)? goalNeed;
}

/// Denemeyi tam sınava oranlar, diğer oturumu son denemenden alır,
/// eksikleri verimli sırayla (net/saat) kapattıkça puan ve sıralamanın nereye gideceğini hesaplar.
GapProjection? projectGaps(AppState s, ExamAnalysis a) {
  final exam = a.exam;
  if (a.sections.isEmpty || a.total == 0) return null;
  final field = s.settings.field;
  final type = field == 'TYT' ? 'SAY' : field;
  final fullOf = <String, int>{
    for (final k in ['TYT', 'AYT']) k: sectionsFor(k, field).fold<int>(0, (x, sec) => x + sec.count),
  };
  final full = fullOf[exam.kind]!;
  final scale = full / a.total;
  final mine = exam.net * scale;

  final otherKind = exam.kind == 'TYT' ? 'AYT' : 'TYT';
  final others = [...s.examsOf(otherKind)]..sort((x, y) => x.date.compareTo(y.date));
  double other;
  String note;
  if (others.isNotEmpty) {
    final o = others.last;
    final oAsked = analyzeExam(s, o).total;
    other = oAsked == 0 ? 0 : o.net * fullOf[otherKind]! / oAsked;
    note = '$otherKind için son $otherKind denemen (${fmtDateShort(o.date)}) alındı';
  } else {
    other = mine / full * fullOf[otherKind]!;
    note = '$otherKind denemen olmadığı için $otherKind\'yi de aynı başarı oranıyla yaptığın varsayıldı';
  }
  double cap(double v, String k) => v.clamp(0, fullOf[k]!.toDouble()).toDouble();
  final tytNow = exam.kind == 'TYT' ? mine : other, aytNow = exam.kind == 'AYT' ? mine : other;

  // Kazanç, konunun YKS'deki ağırlığıyla ve kendi oturumuna (TYT/AYT) yazılır.
  final order = [...a.gaps]..sort((x, y) => (yksGainOf(s, y) / y.hours).compareTo(yksGainOf(s, x) / x.hours));
  final steps = <GapStep>[];
  var h = 0.0, gT = 0.0, gA = 0.0;
  for (final gp in order) {
    h += gp.hours;
    final g = yksGainOf(s, gp);
    if (gp.topic.unit.subject.id.startsWith('tyt')) {
      gT += g;
    } else {
      gA += g;
    }
    final r = rankForNets(type, cap(tytNow + gT, 'TYT'), cap(aytNow + gA, 'AYT'));
    steps.add(GapStep(gp, h, gT + gA, r.rank, r.score));
  }
  final tytAfter = cap(tytNow + gT, 'TYT'), aytAfter = cap(aytNow + gA, 'AYT');

  final goal = s.settings.goal;
  (double, double)? need;
  if (goal != null) {
    final t = netsForRank(goal.type, goal.rank);
    need = (math.max(0, t.tyt - tytAfter).toDouble(), math.max(0, t.ayt - aytAfter).toDouble());
  }
  return GapProjection(
    type: type,
    scale: scale,
    tytNow: tytNow,
    aytNow: aytNow,
    tytAfter: tytAfter,
    aytAfter: aytAfter,
    now: rankForNets(type, tytNow, aytNow),
    after: rankForNets(type, tytAfter, aytAfter),
    steps: steps,
    otherNote: note,
    goalRank: goal?.rank,
    goalNeed: need,
  );
}
