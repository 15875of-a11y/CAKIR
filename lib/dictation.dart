import 'models.dart';
import 'state.dart';
import 'util.dart';

/// Sesle/yazıyla anlatılan günü çalışma kayıtlarına çevirir.
/// Örn: "trigonometriden 30 soru çözdüm 18 doğru 12 yanlış, 65 dakika sürdü.
///       ondan sonra limit hızı bitirdim. saat 3'te oturdum 5'te kalktım"
class DictEntry {
  DictEntry({this.topicId, this.subjectId});
  String? topicId;
  String? subjectId;
  int questions = 0, correct = 0, wrong = 0, minutes = 0;
  bool finished = false;
  bool studying = false;

  bool get hasNumbers => questions > 0 || correct > 0 || wrong > 0 || minutes > 0;
  bool get hasTarget => topicId != null || subjectId != null;
  bool get useful => hasNumbers || (topicId != null && (finished || studying));
}

class DictResult {
  DictResult(this.entries, {this.sessionMinutes});
  final List<DictEntry> entries;

  /// "3'te oturdum 5'te kalktım" gibi oturma-kalkma saatlerinden çıkan süre.
  final int? sessionMinutes;

  int get questions => entries.fold(0, (a, e) => a + e.questions);
  int get minutes => entries.fold(0, (a, e) => a + e.minutes);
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
  'mat': 'mat',
  'geometri': 'mat',
  'fizik': 'fiz',
  'kimya': 'kim',
  'biyoloji': 'biy',
  'tarih': 'tar',
  'cografya': 'cog',
  'felsefe': 'fel',
  'din': 'din',
  'edebiyat': 'edb',
};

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

  Topic? find(List<String> words, {String? subjectKey, String? exam}) {
    Topic? best;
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
        best = t;
      }
    }
    return best;
  }
}

// ---------------------------------------------------------------------------
// Ayrıştırma
// ---------------------------------------------------------------------------

int? _first(RegExp r, String s, [int g = 1]) {
  final m = r.firstMatch(s);
  return m == null ? null : int.tryParse(m.group(g)!);
}

DictResult parseDictation(String text, AppState s) {
  final idx = _TopicIndex(s);
  final f0 = fold(text.replaceAll('’', "'"));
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

  final clauses = f0
      .split(
        RegExp(
          r"[.!?;\n]+|,\s*(?=sonra|ardindan|daha|ondan|bir de|bide)|\b(?:ondan sonra|daha sonra|sonra|ardindan|bir de|bide)\b",
        ),
      )
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .map(digitize);

  final entries = <DictEntry>[];
  for (final c in clauses) {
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
    final topic = refersPrev ? null : idx.find(words, subjectKey: subjectKey, exam: exam);

    final e = DictEntry(topicId: topic?.id);
    if (topic == null && subjectKey != null) {
      final ex = exam ?? 'tyt';
      final sid = '$ex-$subjectKey';
      e.subjectId = s.curriculum.subjectById.containsKey(sid) ? sid : null;
      if (e.subjectId == null && s.curriculum.subjectById.containsKey('ayt-$subjectKey')) {
        e.subjectId = 'ayt-$subjectKey';
      }
    }
    if (topic != null) e.subjectId = topic.unit.subject.id;

    e.questions = _first(RegExp(r'(\d+)\s*(?:tane\s*)?soru'), c) ?? _first(RegExp(r'soru\w*\s*(\d+)'), c) ?? 0;
    e.correct = _first(RegExp(r'(\d+)\s*(?:tane\s*)?dogru'), c) ?? _first(RegExp(r'dogru\w*\s*(\d+)'), c) ?? 0;
    e.wrong = _first(RegExp(r'(\d+)\s*(?:tane\s*)?yanlis'), c) ?? _first(RegExp(r'yanlis\w*\s*(\d+)'), c) ?? 0;
    if (e.questions == 0 && e.correct + e.wrong > 0) e.questions = e.correct + e.wrong;

    var mins = 0;
    final hm = RegExp(r"(\d+)\s*(bucuk\s*)?saat(?!\s*\d+\s*(?:'|te\b|ta\b|de\b|da\b|[:.]\d))(\s*bucuk)?").firstMatch(c);
    if (hm != null) {
      mins += int.parse(hm.group(1)!) * 60;
      if (hm.group(2) != null || hm.group(3) != null) mins += 30;
    } else if (RegExp(r'yarim\s*saat').hasMatch(c)) {
      mins += 30;
    }
    mins += _first(RegExp(r'(\d+)\s*(?:dakika|dk)'), c) ?? 0;
    e.minutes = mins;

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
  } else if (session != null && useful.isEmpty) {
    useful.add(DictEntry()..minutes = session);
  }
  return DictResult(useful, sessionMinutes: session);
}

/// Ayrıştırılan kayıtları uygulamaya yazar; konu durumlarını günceller.
int applyDictation(AppState s, DictResult r, {DateTime? at}) {
  final when = at ?? DateTime.now();
  var n = 0;
  for (final e in r.entries) {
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
