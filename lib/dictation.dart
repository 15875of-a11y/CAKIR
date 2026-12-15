import 'models.dart';
import 'state.dart';
import 'util.dart';

/// Sesle/yazıyla anlatılan günü çalışma kayıtlarına çevirir.
/// Örn: "trigonometriden 30 soru çözdüm 18 doğru 12 yanlış, 65 dakika sürdü.
///       ondan sonra limit hızı bitirdim. saat 3'te oturdum 5'te kalktım"
class DictEntry {
  DictEntry({this.topicId, this.subjectId, this.plan = false, this.day});
  String? topicId;
  String? subjectId;
  int questions = 0, correct = 0, wrong = 0, minutes = 0;
  bool finished = false;
  bool studying = false;

  /// Plan mı ("yarın 2 saat kimya çalışacağım") yoksa yapılmış çalışma mı.
  bool plan;

  /// Planın / kaydın günü (null: bugün).
  DateTime? day;

  /// Planda süre söylendi mi (söylenmediyse boş saate göre dağıtılır).
  bool minutesGiven = false;

  /// Listede olmayan başlık ("Türev").
  String note = '';

  bool get hasNumbers => questions > 0 || correct > 0 || wrong > 0 || minutes > 0;
  bool get hasTarget => topicId != null || subjectId != null;
  bool get useful => plan ? (hasTarget || minutes > 0) : (hasNumbers || (topicId != null && (finished || studying)));
}

class DictResult {
  DictResult(this.entries, {this.sessionMinutes});
  final List<DictEntry> entries;

  /// "3'te oturdum 5'te kalktım" gibi oturma-kalkma saatlerinden çıkan süre.
  final int? sessionMinutes;

  List<DictEntry> get plans => [for (final e in entries) if (e.plan) e];
  List<DictEntry> get done => [for (final e in entries) if (!e.plan) e];

  int get questions => done.fold(0, (a, e) => a + e.questions);
  int get minutes => done.fold(0, (a, e) => a + e.minutes);
  int get plannedMinutes => plans.fold(0, (a, e) => a + e.minutes);
}

// ---------------------------------------------------------------------------
// Sayı kelimeleri → rakam
// ---------------------------------------------------------------------------

const _units = {
  'bir': 1,
  'iki': 2,
  'uc': 3,
  'dort': 4,
  'bes': 5,
  'alti': 6,
  'yedi': 7,
  'sekiz': 8,
  'dokuz': 9,
  'on': 10,
  'yirmi': 20,
  'otuz': 30,
  'kirk': 40,
  'elli': 50,
  'altmis': 60,
  'yetmis': 70,
  'seksen': 80,
  'doksan': 90,
};
const _suffixes = ['', 'te', 'ta', 'de', 'da', 'ten', 'tan', 'den', 'dan', 'e', 'a', 'ye', 'ya'];

/// "on" aynı zamanda "o" zamirinin ekli hâli olabilir (ondan, ona…): sadece saat ekleriyle say.
const _onSuffixes = ['', 'te', 'ta', 'da', 'de'];

/// "beşte" → (5, "te"); sayı kelimesi değilse null.
(int, String)? _numWord(String w) {
  for (final e in _units.entries) {
    if (!w.startsWith(e.key)) continue;
    final rest = w.substring(e.key.length);
    if ((e.key == 'on' ? _onSuffixes : _suffixes).contains(rest)) return (e.value, rest);
  }
  if (w == 'yuz' || w == 'yuzde') return (100, '');
  if (w == 'bin') return (1000, '');
  return null;
}

/// Katlanmış metindeki sayı kelimelerini rakama çevirir ("kırk beş" → "45", "beşte" → "5te").
String digitize(String folded) {
  final words = folded.split(RegExp(r'\s+'));
  final out = <String>[];
  var cur = 0, total = 0;
  var inNum = false;
  String pendingSuffix = '';
  void flush() {
    if (inNum) out.add('${total + cur}$pendingSuffix');
    inNum = false;
    cur = total = 0;
    pendingSuffix = '';
  }

  for (final raw in words) {
    final m = RegExp(r'^([a-z]+)([^a-z]*)$').firstMatch(raw);
    final w = m?.group(1) ?? '';
    final punct = m?.group(2) ?? '';
    final n = m == null ? null : _numWord(w);
    // "bir" tek başına çoğu zaman "bir şey" demek; sadece başka sayı/birimle anlamlı, yine de 1 say.
    if (n != null) {
      final (v, suf) = n;
      if (v == 100) {
        cur = (cur == 0 ? 1 : cur) * 100;
      } else if (v == 1000) {
        total += (cur == 0 ? 1 : cur) * 1000;
        cur = 0;
      } else if (inNum && v < 10 && cur % 10 == 0 && cur > 0) {
        cur += v;
      } else if (inNum && v >= 10 && cur % 100 == 0 && cur > 0) {
        cur += v;
      } else {
        flush();
        cur = v;
      }
      inNum = true;
      pendingSuffix = suf;
      if (suf.isNotEmpty || punct.isNotEmpty) {
        pendingSuffix = suf + punct;
        flush();
      }
      continue;
    }
    flush();
    out.add(raw);
  }
  flush();
  return out.join(' ');
}

// ---------------------------------------------------------------------------
// Konu eşleştirme
// ---------------------------------------------------------------------------

const _stop = {
  've',
  'ile',
  'veya',
  'icin',
  'konu',
  'konusu',
  'konusunu',
  'konusundan',
  'konusunda',
  'temel',
  'giris',
  'kavramlar',
  'kavramlari',
  'ozellikleri',
  'bir',
  'olarak',
  'cesitleri',
  'uygulamalari',
};

const _subjectWords = {
  'turkce': 'tur',
  'paragraf': 'tur',
  'matematik': 'mat',
  'matemati': 'mat', // matematiğe
  'mat': 'mat',
  'geometri': 'mat',
  'fizik': 'fiz',
  'fizig': 'fiz', // fiziğe
  'kimya': 'kim',
  'biyoloji': 'biy',
  'tarih': 'tar',
  'cografya': 'cog',
  'felsefe': 'fel',
  'din': 'din',
  'edebiyat': 'edb',
};

/// Konu listesinde (henüz) olmayan ama sık söylenen başlıklar → ders + etiket.
/// "Türev 1 saat" → AYT Matematik • Türev.
const _hints = <String, (String, String)>{
  'turev': ('ayt-mat', 'Türev'),
  'limit': ('ayt-mat', 'Limit'),
  'integral': ('ayt-mat', 'İntegral'),
  'logaritma': ('ayt-mat', 'Logaritma'),
  'trigonometri': ('ayt-mat', 'Trigonometri'),
  'polinom': ('ayt-mat', 'Polinomlar'),
  'karmasik': ('ayt-mat', 'Karmaşık Sayılar'),
  'dizi': ('ayt-mat', 'Diziler'),
  'olasilik': ('tyt-mat', 'Olasılık'),
  'permutasyon': ('tyt-mat', 'Permütasyon'),
  'kombinasyon': ('tyt-mat', 'Kombinasyon'),
  'problem': ('tyt-mat', 'Problemler'),
  'uslu': ('tyt-mat', 'Üslü Sayılar'),
  'koklu': ('tyt-mat', 'Köklü Sayılar'),
  'mutlak': ('tyt-mat', 'Mutlak Değer'),
  'fonksiyon': ('ayt-mat', 'Fonksiyonlar'),
  'ucgen': ('tyt-mat', 'Üçgenler'),
  'dilbilgisi': ('tyt-tur', 'Dil Bilgisi'),
  'sozcuk': ('tyt-tur', 'Sözcükte Anlam'),
  'cumlede': ('tyt-tur', 'Cümlede Anlam'),
  'organik': ('ayt-kim', 'Organik Kimya'),
  'asit': ('ayt-kim', 'Asitler ve Bazlar'),
  'cozelti': ('ayt-kim', 'Çözeltiler'),
  'elektrokimya': ('ayt-kim', 'Elektrokimya'),
  'gazlar': ('ayt-kim', 'Gazlar'),
  'mol': ('tyt-kim', 'Mol'),
  'vektor': ('ayt-fiz', 'Vektörler'),
  'elektrik': ('ayt-fiz', 'Elektrik'),
  'manyetizma': ('ayt-fiz', 'Manyetizma'),
  'optik': ('tyt-fiz', 'Optik'),
  'dalga': ('tyt-fiz', 'Dalgalar'),
  'momentum': ('ayt-fiz', 'Momentum'),
  'tork': ('ayt-fiz', 'Tork'),
  'salinim': ('ayt-fiz', 'Basit Harmonik Hareket'),
  'atis': ('ayt-fiz', 'Atışlar'),
  'hucre': ('tyt-biy', 'Hücre'),
  'genetik': ('ayt-biy', 'Genetik'),
  'ekoloji': ('tyt-biy', 'Ekoloji'),
  'sinir': ('ayt-biy', 'Sinir Sistemi'),
};

/// Konu eşleşmesinde sayılmayan sözcükler (soru, süre, fiiller, günler).
final _noiseRe = RegExp(
  r'^(?:soru|dogru|yanlis|dakika|saat|bucuk|yarim|calis|cozd|cozec|cozuc|cozme|yapac|yapt|yapca|bitir|bitti|bugun|yarin|sonra|tane|test|gun|hafta|aksam|sabah|ayir|olsun|istiyorum|plan'
  r'|surd|surec|cikt|gect|aldi|oldu|tuttu|otur|kalk|basla|yaklasik|toplam|serbest|karisik|genel)',
);

List<String> _tokens(String folded) => [
  for (final w in folded.split(RegExp(r"[^a-z0-9]+")))
    if (w.length >= 3) w,
];

bool _stemMatch(String a, String b) {
  final s = a.length <= b.length ? a : b;
  final l = identical(s, a) ? b : a;
  if (s.length < 4) return s == l;
  final k = s.length >= 6 ? s.length - 1 : s.length; // "trigonometrik" ~ "trigonometriden"
  return l.startsWith(s.substring(0, k < 5 ? s.length : k));
}

class _TopicIndex {
  _TopicIndex(AppState s) {
    for (final e in s.curriculum.exams) {
      for (final sub in s.visibleSubjects(e)) {
        for (final t in sub.topics) {
          final toks = {
            for (final w in _tokens(fold(t.name)))
              if (!_stop.contains(w)) w,
          }.toList();
          if (toks.isNotEmpty) items.add((t, toks));
        }
      }
    }
  }
  final items = <(Topic, List<String>)>[];

  Topic? find(List<String> words, {String? subjectKey, String? exam}) => findScored(words, subjectKey: subjectKey, exam: exam)?.topic;

  ({Topic topic, int hit})? findScored(List<String> words0, {String? subjectKey, String? exam}) {
    final words = [for (final w in words0) if (!_noiseRe.hasMatch(w)) w];
    Topic? best;
    var bestHit = 0;
    var bestScore = 0.0;
    for (final (t, toks) in items) {
      final sid = t.unit.subject.id;
      if (subjectKey != null && !sid.endsWith('-$subjectKey')) continue;
      if (exam != null && !sid.startsWith(exam)) continue;
      var hit = 0;
      for (final k in toks) {
        if (_subjectWords.keys.any((sw) => sw.length >= 4 && _stemMatch(sw, k))) continue; // "fizik" tek başına konu değil
        if (words.any((w) => _stemMatch(w, k))) hit++;
      }
      if (hit == 0) continue;
      final ratio = hit / toks.length;
      if (hit < 2 && ratio < 0.5 && !(toks.length <= 3 && toks.any((k) => k.length >= 7) && hit >= 1)) continue;
      final score = hit + ratio;
      if (score > bestScore) {
        bestScore = score;
        bestHit = hit;
        best = t;
      }
    }
    return best == null ? null : (topic: best, hit: bestHit);
  }
}

// ---------------------------------------------------------------------------
// Ayrıştırma
// ---------------------------------------------------------------------------

/// Gelecek / niyet: "çalışacağım", "yapcam", "çözeceğim", "istiyorum", "olsun".
final _futureRe = RegExp(
  r'(?:acak|ecek|acag|eceg)|\b\w+[bcdfghjklmnprstvyz](?:cam|cem)\b|\b\w+(?:icam|icem|ucam|ucem)\b'
  r'|\b(?:istiyorum|isterim|planliyorum|planlad\w*|planla|olsun|hedefim|hedefliyorum|niyetim)\b',
);

/// Geçmiş: "çözdüm", "çalıştım", "bitirdik", "sürdü".
final _pastRe = RegExp(r'\b\w{2,}(?:dim|dum|tim|tum|dik|duk|tik|tuk)\b|\b\w{3,}(?:di|du|ti|tu)\b');

const _weekdayWords = ['pazartesi', 'sali', 'carsamba', 'persembe', 'cuma', 'cumartesi', 'pazar'];

/// Cümlede geçen gün: bugün, yarın, öbür gün, dün, hafta günleri, "3 gün sonra", "haftaya".
DateTime? dayIn(String c, DateTime t0) {
  if (RegExp(r'\b(?:obur\s*gun|ertesi\s*gun|yarindan\s*sonra)').hasMatch(c)) return addDays(t0, 2);
  if (RegExp(r'\byarin').hasMatch(c)) return addDays(t0, 1);
  if (RegExp(r'\b(?:evvelsi\s*gun|dunden\s*once)').hasMatch(c)) return addDays(t0, -2);
  if (RegExp(r'\bdun(?:ku|de)?\b').hasMatch(c)) return addDays(t0, -1);
  final later = RegExp(r'(\d+)\s*gun\s*sonra').firstMatch(c);
  if (later != null) return addDays(t0, int.parse(later.group(1)!));
  final next = RegExp(r'\bhaftaya\b|\bgelecek\s*hafta').hasMatch(c);
  final wd = RegExp(r'\b(pazartesi|sali|carsamba|persembe|cumartesi|cuma|pazar)(?:ya|ye|a|e|da|de|ki|leri)?\b').firstMatch(c);
  if (wd != null) {
    final w = _weekdayWords.indexOf(wd.group(1)!) + 1;
    // "Haftaya cuma": gelecek haftanın cuması. Yalnız "cuma": bu haftanın (geçtiyse gelecek) cuması.
    if (next) return addDays(t0, 7 - (t0.weekday - 1) + (w - 1));
    return addDays(t0, (w - t0.weekday) % 7);
  }
  if (next) return addDays(t0, 7);
  if (RegExp(r'\bbugun').hasMatch(c)) return t0;
  return null;
}

/// Cümledeki süre (dakika): "1 saat", "bir buçuk saat", "yarım saat", "45 dakika".
int _minutesIn(String c) {
  var mins = 0;
  final hm = RegExp(r"(\d+)\s*(bucuk\s*)?saat(?!\s*\d+\s*(?:'|te\b|ta\b|de\b|da\b|[:.]\d))(\s*bucuk)?").firstMatch(c);
  if (hm != null) {
    mins += int.parse(hm.group(1)!) * 60;
    if (hm.group(2) != null || hm.group(3) != null) mins += 30;
  } else if (RegExp(r'yarim\s*saat').hasMatch(c)) {
    mins += 30;
  }
  mins += _first(RegExp(r'(\d+)\s*(?:dakika|dk)'), c) ?? 0;
  return mins;
}

/// Cümledeki ders/konu.
({Topic? topic, String? subjectId, String? note}) _targetIn(String c, _TopicIndex idx, AppState s) {
  final words = _tokens(c);
  String? subjectKey;
  for (final w in words) {
    for (final e in _subjectWords.entries) {
      if (w.startsWith(e.key) && (e.key.length >= 4 || w == e.key)) subjectKey ??= e.value;
    }
  }
  final exam = RegExp(r'\btyt\b').hasMatch(c)
      ? 'tyt'
      : RegExp(r'\bayt\b').hasMatch(c)
      ? 'ayt'
      : null;
  final refersPrev = RegExp(r'\b(bu|o|ayni)\s+konu').hasMatch(c);
  if (refersPrev) return (topic: null, subjectId: null, note: null);
  // Listede olmayan sık başlıklar (türev, limit…): önce o dersin konularında ara.
  (String, String)? hint;
  for (final w in words) {
    for (final e in _hints.entries) {
      if (w.startsWith(e.key)) hint ??= e.value;
    }
  }
  if (hint != null && (subjectKey == null || subjectKey == hint.$1.split('-').last)) {
    final (hsid, label) = hint;
    final key = _hints.entries.firstWhere((e) => e.value == hint).key;
    var topic = idx.find([for (final w in words) if (w.startsWith(key)) w], subjectKey: hsid.split('-').last, exam: exam);
    if (topic == null) {
      final any = idx.findScored(words, exam: exam);
      if (any != null && any.hit >= 2) topic = any.topic;
    }
    if (topic != null) return (topic: topic, subjectId: topic.unit.subject.id, note: null);
    var sid = hsid;
    if (exam != null && s.curriculum.subjectById.containsKey('$exam-${hsid.split('-').last}')) sid = '$exam-${hsid.split('-').last}';
    if (s.curriculum.subjectById.containsKey(sid)) return (topic: null, subjectId: sid, note: label);
  }
  final topic = idx.find(words, subjectKey: subjectKey, exam: exam);
  if (topic != null) return (topic: topic, subjectId: topic.unit.subject.id, note: null);
  if (subjectKey == null) return (topic: null, subjectId: null, note: null);
  final sid = '${exam ?? 'tyt'}-$subjectKey';
  if (s.curriculum.subjectById.containsKey(sid)) return (topic: null, subjectId: sid, note: null);
  if (s.curriculum.subjectById.containsKey('ayt-$subjectKey')) return (topic: null, subjectId: 'ayt-$subjectKey', note: null);
  return (topic: null, subjectId: null, note: null);
}

int? _first(RegExp r, String s, [int g = 1]) {
  final m = r.firstMatch(s);
  return m == null ? null : int.tryParse(m.group(g)!);
}

/// [planDefault]: fiil yoksa cümle plan sayılsın mı ("Sesle planla" ekranı).
/// [day]: gün söylenmeyen planlar bu güne yazılır (Ajanda'da seçili gün).
DictResult parseDictation(String text, AppState s, {bool planDefault = false, DateTime? day, DateTime? now}) {
  final idx = _TopicIndex(s);
  final t0 = dayOf(now ?? DateTime.now());
  final plans = <DictEntry>[];
  var mode = planDefault;
  DateTime? planDay = day == null ? null : dayOf(day);
  // "1,5 saat" / "2.5 saat" → dakika (virgül ve nokta cümleyi bölmesin).
  final f0 = fold(text.replaceAll('’', "'")).replaceAllMapped(
    RegExp(r'(\d+)[,.](\d+)\s*saat'),
    (m) => '${(double.parse('${m[1]}.${m[2]}') * 60).round()} dakika',
  );
  final f = digitize(f0);

  // Oturma / kalkma saatleri (tüm metin)
  int? sitAt, upAt;
  final timeRe = RegExp(r"(?:saat\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*'?(?:te|ta|de|da|gibi)?\s+(\w+)");
  for (final m in timeRe.allMatches(f)) {
    final verb = m.group(3)!;
    final h = int.parse(m.group(1)!);
    final mi = int.tryParse(m.group(2) ?? '') ?? 0;
    if (h > 23 || mi > 59) continue;
    final v = h * 60 + mi;
    if (RegExp(r'^(otur|basla|gectim|masaya)').hasMatch(verb)) sitAt ??= v;
    if (RegExp(r'^(kalk|birak|bitir|ara\b|cikt)').hasMatch(verb)) upAt = v;
  }
  int? session;
  if (sitAt != null && upAt != null) {
    var d = upAt - sitAt;
    if (d < 0) d += 12 * 60;
    if (d <= 0) d += 12 * 60;
    if (d > 0 && d <= 12 * 60) session = d;
  }

  // Cümleler → parçalar. Fiil çoğu zaman cümle sonunda: "bugün 1 saat türev, 30 dk paragraf çalışacağım".
  final clauses = <(String, bool?, DateTime?)>[];
  for (final sent0 in f0.split(RegExp(r'[.!?;\n]+'))) {
    final sent = digitize(sent0.trim());
    if (sent.isEmpty) continue;
    final sMode = _futureRe.hasMatch(sent)
        ? true
        : _pastRe.hasMatch(sent)
        ? false
        : null;
    final sDay = dayIn(sent, t0);
    for (final c0 in sent.split(RegExp(r',|\b(?:ondan sonra|daha sonra|sonra|ardindan|bir de|bide)\b'))) {
      final c = c0.trim();
      if (c.isNotEmpty) clauses.add((c, sMode, sDay));
    }
  }

  final entries = <DictEntry>[];
  for (final (c, sMode, sDay) in clauses) {
    final day = dayIn(c, t0) ?? sDay;
    final own = _futureRe.hasMatch(c)
        ? true
        : _pastRe.hasMatch(c)
        ? false
        : null;
    final isPlan = own ??
        sMode ??
        (day != null && day.isAfter(t0)
            ? true
            : day != null && day.isBefore(t0)
            ? false
            : mode);
    mode = isPlan;
    if (isPlan) {
      planDay = day ?? planDay ?? t0;
      _planClause(c, planDay, t0, plans, idx, s);
      continue;
    }

    final tg = _targetIn(c, idx, s);
    final e = DictEntry(topicId: tg.topic?.id, subjectId: tg.subjectId)..note = tg.note ?? '';
    if (day != null && day.isBefore(t0)) e.day = day;

    e.questions = _first(RegExp(r'(\d+)\s*(?:tane\s*)?soru'), c) ?? _first(RegExp(r'soru\w*\s*(\d+)'), c) ?? 0;
    e.correct = _first(RegExp(r'(\d+)\s*(?:tane\s*)?dogru'), c) ?? _first(RegExp(r'dogru\w*\s*(\d+)'), c) ?? 0;
    e.wrong = _first(RegExp(r'(\d+)\s*(?:tane\s*)?yanlis'), c) ?? _first(RegExp(r'yanlis\w*\s*(\d+)'), c) ?? 0;
    if (e.questions == 0 && e.correct + e.wrong > 0) e.questions = e.correct + e.wrong;

    e.minutes = _minutesIn(c);

    final endTime = RegExp(r"\d+\s*'?(?:te|ta|de|da)?\s*(?:bitirdim|birak)").hasMatch(c);
    e.finished =
        !endTime &&
        RegExp(r'\b(bitirdim|bitti|tamamladim|hallettim|tamamen\s+ogrendim)').hasMatch(c) &&
        !RegExp(r'(soru\w*|test\w*|kitab\w*)\s+bitirdim').hasMatch(c);
    e.studying = RegExp(r'(calistim|basladim|kaldim|buradayim|devam|ugrastim|tekrar)').hasMatch(c);

    // Bağlam: konusuz sayı → önceki kayda; sayısız konu → önceki konusuz kayda.
    final prev = entries.isEmpty ? null : entries.last;
    if (!e.hasTarget && prev != null) {
      prev.questions = prev.questions == 0 ? e.questions : prev.questions;
      prev.correct = prev.correct == 0 ? e.correct : prev.correct;
      prev.wrong = prev.wrong == 0 ? e.wrong : prev.wrong;
      prev.minutes += e.minutes;
      if (prev.questions == 0 && prev.correct + prev.wrong > 0) prev.questions = prev.correct + prev.wrong;
      prev.finished |= e.finished;
      prev.studying |= e.studying;
      continue;
    }
    if (e.hasTarget && prev != null && !prev.hasTarget && prev.hasNumbers && !e.hasNumbers) {
      prev.topicId = e.topicId;
      prev.subjectId = e.subjectId;
      prev.finished |= e.finished;
      continue;
    }
    if (e.hasTarget || e.hasNumbers) entries.add(e);
  }

  final useful = entries.where((e) => e.useful).toList();
  // Oturma-kalkma süresi: hiç süre söylenmediyse kayıtlara dağıt.
  if (session != null && useful.isNotEmpty && useful.every((e) => e.minutes == 0)) {
    final withQ = useful.where((e) => e.questions > 0 || e.topicId != null).toList();
    final list = withQ.isEmpty ? useful : withQ;
    final per = session ~/ list.length;
    for (final e in list) {
      e.minutes = per;
    }
  } else if (session != null && useful.isEmpty && plans.isEmpty) {
    useful.add(DictEntry()..minutes = session);
  }
  _fillPlanMinutes(plans, s);
  return DictResult([...useful, ...plans.where((e) => e.useful)], sessionMinutes: session);
}

/// Plan cümlesi: virgülle (ve sayı varsa "ve" ile) ayrılan her parça bir seçim olur.
void _planClause(String c, DateTime day, DateTime t0, List<DictEntry> plans, _TopicIndex idx, AppState s) {
  final parts = <String>[];
  for (final piece in c.split(',')) {
    final ve = piece.split(RegExp(r'\s+ve\s+'));
    if (ve.length > 1 && ve.any((x) => RegExp(r'\d').hasMatch(x))) {
      parts.addAll(ve);
    } else {
      parts.add(piece);
    }
  }
  for (final raw in parts) {
    final part = raw.trim();
    if (part.isEmpty) continue;
    final d = dayIn(part, t0) ?? day;
    final tg = _targetIn(part, idx, s);
    final mins = _minutesIn(part);
    final prev = plans.isEmpty ? null : plans.last;
    if (tg.topic == null && tg.subjectId == null) {
      if (mins == 0) continue;
      // "kimya çalışacağım, 2 saat": süre önceki süresiz plana gider.
      if (prev != null && !prev.minutesGiven && sameDay(prev.day!, d)) {
        prev
          ..minutes = mins
          ..minutesGiven = true;
        continue;
      }
      plans.add(DictEntry(plan: true, day: d)
        ..minutes = mins
        ..minutesGiven = true);
      continue;
    }
    // Aynı konu art arda geldiyse ("kuvvet ve hareket") birleştir.
    if (prev != null && sameDay(prev.day!, d) && prev.topicId == tg.topic?.id && prev.subjectId == tg.subjectId && prev.note == (tg.note ?? '')) {
      if (mins > 0) {
        prev
          ..minutes = (prev.minutesGiven ? prev.minutes : 0) + mins
          ..minutesGiven = true;
      }
      continue;
    }
    plans.add(DictEntry(topicId: tg.topic?.id, subjectId: tg.subjectId, plan: true, day: d)
      ..note = tg.note ?? ''
      ..minutes = mins
      ..minutesGiven = mins > 0);
  }
}

/// Süresi söylenmeyen planlar: o günün boş saatine eşit bölünür (30–120 dk, 15'lik).
void _fillPlanMinutes(List<DictEntry> plans, AppState s) {
  final target = s.hourTargets.target;
  final days = {for (final e in plans) dayOf(e.day!)};
  for (final d in days) {
    final list = [for (final e in plans) if (sameDay(e.day!, d)) e];
    final open = [for (final e in list) if (!e.minutesGiven) e];
    if (open.isEmpty) continue;
    final used = s.picksOn(d).fold<int>(0, (a, x) => a + x.minutes) + list.where((e) => e.minutesGiven).fold<int>(0, (a, e) => a + e.minutes);
    final left = target - used;
    final per = left <= 0 ? 45 : ((left / open.length / 15).round() * 15).clamp(30, 120);
    for (final e in open) {
      e.minutes = per;
    }
  }
}

/// Ayrıştırılan kayıtları uygulamaya yazar; konu durumlarını günceller.
int applyDictation(AppState s, DictResult r, {DateTime? at}) {
  final now = at ?? DateTime.now();
  var n = 0;
  for (final e in r.entries) {
    if (e.plan) {
      s.addPick(
        StudyPick(
          id: newId(),
          date: e.day ?? now,
          subjectId: e.subjectId,
          topicId: e.topicId,
          minutes: e.minutes <= 0 ? 60 : e.minutes,
          note: e.note,
        ),
      );
      n++;
      continue;
    }
    final d = e.day;
    final when = d != null && !sameDay(d, now) ? DateTime(d.year, d.month, d.day, 20) : now;
    if (e.hasNumbers) {
      s.addLog(
        StudyLog(
          id: newId(),
          date: when,
          topicId: e.topicId,
          subjectId: e.subjectId,
          minutes: e.minutes,
          questions: e.questions,
          correct: e.correct.clamp(0, e.questions == 0 ? e.correct : e.questions),
          wrong: e.wrong.clamp(0, e.questions == 0 ? e.wrong : e.questions),
        ),
      );
      n++;
    }
    final t = e.topicId;
    if (t != null) {
      if (e.finished) {
        s.setStatus(t, TopicStatus.done);
      } else if (s.statusOf(t) == TopicStatus.none) {
        s.setStatus(t, TopicStatus.studying);
      }
    }
  }
  return n;
}
