// Dershane haftalık çizelgesi ("fiş"): her güne yazılan işler. Çizelgedekiler plan,
// dışında yaptıkların "ekstra" sayılır. Kayıtlardan kendiliğinden ilerler, elle de işaretlenir.

import 'daily.dart';
import 'dictation.dart' show matchStudyText;
import 'models.dart';
import 'state.dart';
import 'util.dart';

enum SheetKind { paragraf, geometri, topic, other }

/// Dershanede bir test ~12 soru sayılır.
const questionsPerTest = 12;

class SheetItem {
  SheetItem({
    required this.id,
    required this.day,
    required this.text,
    required this.kind,
    this.subjectId,
    this.topicId,
    this.tests = 0,
    this.questions = 0,
    this.video = false,
    this.review = false,
    this.done = false,
  });

  final String id;

  /// Çizelgenin ilk gününden itibaren gün (0 … 6). Pazartesi başlayan çizelgede 0 Pazartesi,
  /// cumartesi başlayanda 0 Cumartesi.
  final int day;
  final String text;
  final SheetKind kind;
  final String? subjectId;
  final String? topicId;
  final int tests;
  final int questions;
  final bool video, review;

  /// Elle "yaptım" dedin.
  bool done;

  /// Aynı madde başka güne (hafta başı değişince yeniden sıralama).
  SheetItem withDay(int d) => SheetItem(
    id: id,
    day: d,
    text: text,
    kind: kind,
    subjectId: subjectId,
    topicId: topicId,
    tests: tests,
    questions: questions,
    video: video,
    review: review,
    done: done,
  );

  /// Hedef: soru sayısı; soru yoksa (yalnız video / konu) dakika.
  int get targetQuestions => questions > 0 ? questions : tests * questionsPerTest;
  int get targetMinutes => targetQuestions > 0 ? 0 : (video ? 30 : 40);

  String get key => switch (kind) {
    SheetKind.paragraf => 'par',
    SheetKind.geometri => 'geo',
    SheetKind.topic => topicId != null ? 'tp:$topicId' : (subjectId != null ? 'sb:$subjectId' : 'id:$id'),
    SheetKind.other => 'id:$id',
  };

  factory SheetItem.fromJson(Map<String, dynamic> j) => SheetItem(
    id: j['id'] as String,
    day: (j['g'] ?? 0) as int,
    text: (j['t'] ?? '') as String,
    kind: SheetKind.values[(j['k'] ?? 3) as int],
    subjectId: j['sb'] as String?,
    topicId: j['tp'] as String?,
    tests: (j['ts'] ?? 0) as int,
    questions: (j['q'] ?? 0) as int,
    video: (j['v'] ?? false) as bool,
    review: (j['r'] ?? false) as bool,
    done: (j['d'] ?? false) as bool,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'g': day,
    't': text,
    'k': kind.index,
    if (subjectId != null) 'sb': subjectId,
    if (topicId != null) 'tp': topicId,
    if (tests != 0) 'ts': tests,
    if (questions != 0) 'q': questions,
    if (video) 'v': true,
    if (review) 'r': true,
    if (done) 'd': true,
  };
}

class WeekSheet {
  WeekSheet({required this.id, required this.start, required this.items, this.goals = '', this.note = ''});

  final String id;

  /// Haftanın ilk günü (hafta başı ayarı; eski çizelgelerde pazartesi).
  final DateTime start;
  final List<SheetItem> items;
  String goals;
  String note;

  DateTime get end => addDays(start, 7);
  bool contains(DateTime d) => !dayOf(d).isBefore(start) && dayOf(d).isBefore(end);
  List<SheetItem> itemsOn(int day) => [
    for (final x in items)
      if (x.day == day) x,
  ];

  factory WeekSheet.fromJson(Map<String, dynamic> j) => WeekSheet(
    id: j['id'] as String,
    start: DateTime.parse(j['s'] as String),
    items: [for (final x in (j['it'] ?? const [])) SheetItem.fromJson(Map<String, dynamic>.from(x as Map))],
    goals: (j['h'] ?? '') as String,
    note: (j['no'] ?? '') as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    's': start.toIso8601String(),
    'it': [for (final x in items) x.toJson()],
    if (goals.isNotEmpty) 'h': goals,
    if (note.isNotEmpty) 'no': note,
  };
}

/// Pazartesi.
DateTime mondayOf(DateTime d) => addDays(dayOf(d), -(d.weekday - 1));

/// Yeni çizelge hangi hafta için: hafta başından ([startDay], varsayılan cumartesi) itibaren bu hafta;
/// haftanın son günü girilen çizelge gelecek haftanındır.
DateTime defaultSheetWeek([DateTime? now, int startDay = DateTime.saturday]) {
  final d = dayOf(now ?? DateTime.now());
  final ws = addDays(d, -((d.weekday - startDay + 7) % 7));
  return daysBetween(ws, d) >= 6 ? addDays(ws, 7) : ws;
}

/// Çizelgenin [d]. gününün adı ("Cumartesi").
String sheetDayName(WeekSheet w, int d) => sheetDayNames[(w.start.weekday - 1 + d) % 7];

// ---------------------------------------------------------------------------
// Metin ↔ çizelge
// ---------------------------------------------------------------------------

const sheetDayNames = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
const _dayKeys = ['pazartesi', 'sali', 'carsamba', 'persembe', 'cuma', 'cumartesi', 'pazar'];
const _dayShort = ['pzt', 'sal', 'car', 'per', 'cum', 'cmt', 'paz'];

/// Çizelgeyi düzenlenebilir metne çevirir.
String sheetToText(WeekSheet w) {
  final b = StringBuffer();
  if (w.goals.isNotEmpty) b.writeln('Hedefler: ${w.goals}\n');
  for (var d = 0; d < 7; d++) {
    final list = w.itemsOn(d);
    if (list.isEmpty) continue;
    b.writeln('${sheetDayName(w, d)}:');
    for (final x in list) {
      b.writeln('- ${x.text}');
    }
    b.writeln();
  }
  return b.toString().trim();
}

int? _dayOfLine(String folded) {
  final m = RegExp(r'^\s*([a-z]+)\s*[:\-–]?').firstMatch(folded);
  if (m == null) return null;
  final w = m[1]!;
  // "cumartesi" "cuma"dan önce bakılmalı.
  for (final i in [5, 0, 1, 2, 3, 4, 6]) {
    if (w == _dayKeys[i] || w == _dayShort[i]) return i;
  }
  return null;
}

/// Bir satırı çizelge maddesine çevirir ("Fizik → Newton konu tekrarı, 3 test").
SheetItem? parseSheetLine(String line, int day, AppState s) {
  var t = line.trim().replaceFirst(RegExp(r'^[-•*·]+\s*'), '').trim();
  if (t.isEmpty || !RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]').hasMatch(t)) return null;
  final f = fold(t);
  final num = RegExp(r'(\d+)\s*(?:/\s*\d+)?\s*(?:test|tst)').firstMatch(f);
  final tests = num == null ? 0 : int.parse(num[1]!);
  final soru =
      RegExp(r'(\d+)\s*(?:soru|paragraf|geometri)').firstMatch(f) ??
      RegExp(r'(?:paragraf|geometri)\D{0,6}(\d+)').firstMatch(f);
  final id = newId();
  if (f.contains('paragraf') && !RegExp(r'fizik|kimya|biyoloji|matematik').hasMatch(f)) {
    return SheetItem(
      id: id,
      day: day,
      text: t,
      kind: SheetKind.paragraf,
      subjectId: 'tyt-tur',
      questions: soru == null ? 20 : int.parse(soru[1]!),
    );
  }
  if (RegExp(r'\bgeometri\b').hasMatch(f) && tests == 0 && !f.contains('analitik')) {
    return SheetItem(
      id: id,
      day: day,
      text: t,
      kind: SheetKind.geometri,
      subjectId: 'tyt-mat',
      questions: soru == null ? 20 : int.parse(soru[1]!),
    );
  }
  final m = matchStudyText(s, t);
  final topic = m.topic;
  String? sid = topic?.unit.subject.id ?? m.hintSubjectId;
  if (sid == null && m.subjectKey != null) {
    final cands = [
      for (final e in s.curriculum.exams)
        for (final sb in e.subjects)
          if (sb.id.endsWith('-${m.subjectKey}')) sb.id,
    ];
    sid = cands.where((x) => x.startsWith('ayt')).firstOrNull ?? cands.firstOrNull;
  }
  if (sid == null && tests == 0) {
    return SheetItem(id: id, day: day, text: t, kind: SheetKind.other);
  }
  return SheetItem(
    id: id,
    day: day,
    text: t,
    kind: SheetKind.topic,
    subjectId: sid,
    topicId: topic?.id,
    tests: tests,
    questions: tests == 0 && soru != null ? int.parse(soru[1]!) : 0,
    video: f.contains('video'),
    review: f.contains('tekrar'),
  );
}

/// Metinden çizelge: "Pazartesi:" başlıkları ve altındaki satırlar; "Hedefler:" satırı.
/// Aynı gün aynı metinli maddenin işareti korunur.
WeekSheet parseSheetText(String text, AppState s, {required DateTime start, String? id, WeekSheet? old}) {
  final items = <SheetItem>[];
  final goals = <String>[];
  int? day;
  var inGoals = false;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final f = fold(line);
    if (f.startsWith('hedef')) {
      inGoals = true;
      final rest = line.replaceFirst(RegExp(r'^[^:]*:\s*'), '');
      if (rest != line && rest.isNotEmpty) goals.add(rest);
      continue;
    }
    if (f.startsWith('degerlendirme') || f.startsWith('not')) {
      inGoals = false;
      day = null;
      continue;
    }
    final wd = _dayOfLine(f);
    var body = line;
    if (wd != null) {
      // Gün adı → çizelgenin ilk gününden itibaren sıra (cumartesi başlayan haftada Cumartesi 0).
      day = (wd - (start.weekday - 1) + 7) % 7;
      inGoals = false;
      body = line.replaceFirst(RegExp(r'^\s*\S+\s*[:\-–]?\s*'), '');
      if (body.isEmpty) continue;
    }
    if (inGoals && day == null) {
      goals.add(body.replaceFirst(RegExp(r'^[-•*·]+\s*'), ''));
      continue;
    }
    if (day == null) continue;
    for (final part in body.split(RegExp(r'\s*;\s*'))) {
      final it = parseSheetLine(part, day, s);
      if (it == null) continue;
      final was = old?.items.where((x) => x.day == it.day && fold(x.text) == fold(it.text)).firstOrNull;
      if (was != null && was.done) it.done = true;
      items.add(it);
    }
  }
  return WeekSheet(
    id: id ?? old?.id ?? newId(),
    start: start,
    items: items,
    goals: goals.join(' • '),
    note: old?.note ?? '',
  );
}

/// Fotoğraftan çizelgeyi okutmak için Gemini istemi: cevap doğrudan uygulamanın metin biçiminde.
String sheetPhotoPrompt() => '''Bu fotoğraf bir öğrencinin dershaneden aldığı el yazısı "Haftalık Plan ve Takip Çizelgesi". Kutulardaki yazıları aynen oku ve AŞAĞIDAKİ BİÇİMDE düz metin olarak yaz. Başka hiçbir açıklama ekleme.

Hedefler: (Hedefler kutusundaki yazılar, noktalı virgülle)

Pazartesi:
- 20 paragraf
- Fizik → Newton konu tekrarı, 3 test

Salı:
- ...

Kurallar:
- Her gün başlığı ayrı satırda: Pazartesi, Salı, Çarşamba, Perşembe, Cuma, Cumartesi, Pazar. Boş günü yazma.
- Her iş ayrı satırda, başında "- ". Ders adını başa yaz (Fizik, Kimya, Biyoloji, Matematik, Türkçe…), sonra "→" ve konu.
- "3 test", "3/4 test", "video", "tekrar", "konu" gibi notları aynen koru. "+" işaretini virgüle çevir.
- Çizgi, karalama, "//" gibi işaretleri yazma. Okuyamadığın kelimeyi en yakın ders konusuyla tahmin et.''';

// ---------------------------------------------------------------------------
// İlerleme: kayıtlardan kendiliğinden
// ---------------------------------------------------------------------------

class ItemProgress {
  ItemProgress(this.got, this.target, this.minutes, this.manual);
  final int got, target;
  final int minutes;
  final bool manual;

  /// Soru hedefi yoksa dakikaya bakılır.
  bool byMinutes = false;
  int targetMin = 0;

  double get frac {
    if (manual) return 1;
    if (byMinutes) return targetMin == 0 ? 0 : (minutes / targetMin).clamp(0.0, 1.0);
    return target == 0 ? 0 : (got / target).clamp(0.0, 1.0);
  }

  bool get done => frac >= 1;
}

class ExtraLine {
  ExtraLine(this.label, this.subjectId, this.minutes, this.questions, this.inSheet);
  final String label;
  final String? subjectId;
  int minutes, questions;

  /// Çizelgede olan işin hedef üstü kısmı mı, hiç olmayan iş mi?
  final bool inSheet;
}

class SheetReport {
  SheetReport(this.items, this.extras);
  final Map<String, ItemProgress> items;
  final List<ExtraLine> extras;

  int get doneCount => items.values.where((p) => p.done).length;
  double get pct => items.isEmpty ? 0 : items.values.fold(0.0, (a, p) => a + p.frac) / items.length;
  int get extraMinutes => extras.fold(0, (a, e) => a + e.minutes);
  int get extraQuestions => extras.fold(0, (a, e) => a + e.questions);

  /// Haftalık performans: 0–5 yıldız (plana uyum + ekstra).
  int get stars => items.isEmpty ? 0 : ((pct * 5).floor() + (extraMinutes >= 120 && pct >= 0.6 ? 1 : 0)).clamp(0, 5);
}

SheetReport sheetReport(AppState s, WeekSheet w) {
  final logs = [
    for (final l in s.logs)
      if (w.contains(l.date)) l,
  ];
  String keyOf(StudyLog l) {
    if (isParagraph(l)) return 'par';
    if (isGeometryLog(s, l)) return 'geo';
    if (l.topicId != null) return 'tp:${l.topicId}';
    return 'sb:${l.subjectId ?? ''}';
  }

  final itemKeys = {for (final x in w.items) x.key};
  // Konusu çizelgede olmayan ama dersi "ders" maddesinde olan kayıt o maddeye sayılır.
  String bucket(StudyLog l) {
    final k = keyOf(l);
    if (itemKeys.contains(k)) return k;
    final sk = 'sb:${l.subjectId ?? s.curriculum.topicById[l.topicId]?.unit.subject.id ?? ''}';
    if (k.startsWith('tp:') && itemKeys.contains(sk)) return sk;
    return k;
  }

  // Havuzlar: paragraf / geometri gün gün, konular hafta boyunca.
  final poolQ = <String, int>{}, poolM = <String, int>{};
  final dayQ = <String, int>{}, dayM = <String, int>{};
  final labels = <String, (String, String?)>{};
  for (final l in logs) {
    final b = bucket(l);
    final d = daysBetween(w.start, dayOf(l.date));
    if (b == 'par' || b == 'geo') {
      dayQ['$b@$d'] = (dayQ['$b@$d'] ?? 0) + l.questions;
      dayM['$b@$d'] = (dayM['$b@$d'] ?? 0) + l.minutes;
    }
    poolQ[b] = (poolQ[b] ?? 0) + l.questions;
    poolM[b] = (poolM[b] ?? 0) + l.minutes;
    final t = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
    labels[b] ??= switch (b) {
      'par' => ('Paragraf', 'tyt-tur'),
      'geo' => ('Geometri', 'tyt-mat'),
      _ => (
        t != null ? '${t.subject.name} • ${t.name}' : (s.curriculum.subjectById[l.subjectId]?.fullName ?? 'Diğer'),
        t?.subject.id ?? l.subjectId,
      ),
    };
  }

  final out = <String, ItemProgress>{};
  final usedQ = <String, int>{}, usedM = <String, int>{};
  final sorted = [...w.items]..sort((a, b) => a.day.compareTo(b.day));
  for (final x in sorted) {
    final k = x.key;
    final daily = x.kind == SheetKind.paragraf || x.kind == SheetKind.geometri;
    final availQ = daily ? (dayQ['$k@${x.day}'] ?? 0) - (usedQ['$k@${x.day}'] ?? 0) : (poolQ[k] ?? 0) - (usedQ[k] ?? 0);
    final availM = daily ? (dayM['$k@${x.day}'] ?? 0) - (usedM['$k@${x.day}'] ?? 0) : (poolM[k] ?? 0) - (usedM[k] ?? 0);
    final tq = x.targetQuestions, tm = x.targetMinutes;
    final takeQ = x.kind == SheetKind.other ? 0 : (tq == 0 ? 0 : availQ.clamp(0, tq));
    final takeM = x.kind == SheetKind.other
        ? 0
        : (tq == 0 ? availM.clamp(0, tm) : (availQ <= 0 ? 0 : (availM * takeQ / availQ).round()));
    final uk = daily ? '$k@${x.day}' : k;
    usedQ[uk] = (usedQ[uk] ?? 0) + takeQ;
    usedM[uk] = (usedM[uk] ?? 0) + takeM;
    if (daily) {
      usedQ[k] = (usedQ[k] ?? 0) + takeQ;
      usedM[k] = (usedM[k] ?? 0) + takeM;
    }
    out[x.id] = ItemProgress(takeQ, tq, takeM, x.done)
      ..byMinutes = tq == 0
      ..targetMin = tm;
  }

  final extras = <ExtraLine>[];
  for (final e in poolQ.keys) {
    final q = (poolQ[e] ?? 0) - (usedQ[e] ?? 0);
    final m = (poolM[e] ?? 0) - (usedM[e] ?? 0);
    if (q <= 0 && m <= 0) continue;
    final (label, sid) = labels[e]!;
    extras.add(ExtraLine(label, sid, m < 0 ? 0 : m, q < 0 ? 0 : q, itemKeys.contains(e)));
  }
  extras.sort((a, b) => b.minutes.compareTo(a.minutes));
  return SheetReport(out, extras);
}

extension SheetState on AppState {
  /// Bugünü içeren çizelge; yoksa en geç 2 gün içinde başlayacak olan.
  WeekSheet? get currentSheet {
    final t0 = today();
    for (final w in sheets) {
      if (w.contains(t0)) return w;
    }
    WeekSheet? next;
    for (final w in sheets) {
      if (w.start.isAfter(t0) && daysBetween(t0, w.start) <= 2 && (next == null || w.start.isBefore(next.start))) {
        next = w;
      }
    }
    return next;
  }

  WeekSheet? sheetFor(DateTime start) => sheets.where((w) => sameDay(w.start, start)).firstOrNull;
}
