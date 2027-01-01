import 'dart:math' as math;
import 'dart:ui' show Color;

import 'models.dart';
import 'state.dart';
import 'util.dart';
import 'week.dart' show planWeekStart;

/// Yanlış nedenleri (kontrol ederken her yanlışa bir neden yazılır).
const mistakeReasons = <String, String>{
  'bilgi': 'Bilgi eksiği',
  'islem': 'İşlem hatası',
  'dikkat': 'Dikkatsizlik',
  'sure': 'Süre / acele',
};

/// Nedenin kısa açıklaması (seçerken).
const mistakeReasonHints = <String, String>{
  'bilgi': 'Konuyu ya da kavramı bilmiyordum',
  'islem': 'Yol doğruydu, hesapta hata yaptım',
  'dikkat': 'Soruyu ya da şıkkı yanlış okudum',
  'sure': 'Yetiştiremedim, acele ettim',
};

/// Neden çoksa ne yapmalı.
const mistakeReasonTips = <String, String>{
  'bilgi': 'Bu yanlışlar konu eksiğinden: o konunun anlatımına dön, kısa not çıkar, sonra 10–15 kolay soruyla pekiştir.',
  'islem': 'İşlem hatası çok: sonucu bulunca bir kez geri dönüp işlemi kontrol et, karalamayı sıralı yaz, kesir ve işaretlere dikkat.',
  'dikkat': 'Dikkatsizlik çok: soru kökünü sonuna kadar oku, "değildir / yanlıştır" gibi olumsuz ifadelerin altını çiz, şıkları eleyerek işaretle.',
  'sure': 'Süre yetmiyor: önce emin olduklarını çöz, takıldığını işaretleyip geç; bölüm sonunda dön. Süreli denemeyi artır.',
};

const _examColor = Color(0xFF8B5CF6);
const _grey = Color(0xFF94A3B8);

/// Kontrol edilecek bir kalem: çalışma kaydı ya da deneme.
class MistakeItem {
  MistakeItem({
    required this.id,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.questions,
    required this.correct,
    required this.wrong,
    required this.blank,
    this.log,
    this.exam,
    this.subjectId,
    this.review,
  });

  final String id;
  final DateTime date;
  final String title, subtitle;
  final Color color;
  final int questions, correct, wrong, blank;
  final StudyLog? log;
  final MockExam? exam;
  final String? subjectId;
  final WrongReview? review;

  bool get isExam => exam != null;

  /// Kontrol edilecek soru: yanlış + boş.
  int get todo => wrong + blank;
  int get done => math.min(review?.done ?? 0, todo);
  int get left => todo - done;
  bool get complete => todo > 0 && left == 0;
  bool get started => done > 0;
}

/// Bir dersin çalışma kayıtlarındaki soru / doğru / yanlış / boş ve kontrol durumu.
class MistakeSubject {
  MistakeSubject(this.id, this.name, this.color);
  final String id, name;
  final Color color;
  int questions = 0, correct = 0, wrong = 0, blank = 0, done = 0, logs = 0;
  int get todo => wrong + blank;
  int get left => todo - done;
  double? get acc => questions == 0 ? null : correct / questions;
}

class MistakeReport {
  MistakeReport._();

  /// Yanlışı ya da boşu olan kayıtlar ve denemeler.
  final List<MistakeItem> items = [];

  /// Soru çözülmüş ama doğru / yanlışı girilmemiş kayıtlar.
  final List<StudyLog> ungraded = [];

  final Map<String, MistakeSubject> subjects = {};

  /// Neden → soru sayısı (kontrol edilenlerden).
  final Map<String, int> reasons = {};

  int wrong = 0, blank = 0, todo = 0, done = 0;
  int examTodo = 0, examDone = 0;

  /// Bu haftanın (hafta başlangıcından beri) yanlış + boşu ve kontrol edileni.
  int weekTodo = 0, weekDone = 0;

  /// Bugünün.
  int todayTodo = 0, todayDone = 0;

  int get left => todo - done;
  int get reasonTotal => reasons.values.fold(0, (a, b) => a + b);
  bool get isEmpty => items.isEmpty && ungraded.isEmpty;

  /// Kontrol bekleyenler, en yenisi üstte.
  List<MistakeItem> get pending => [for (final x in items) if (x.left > 0) x]..sort((a, b) => b.date.compareTo(a.date));

  /// Tamamen kontrol edilenler, en son kontrol edilen üstte.
  List<MistakeItem> get reviewed =>
      [for (final x in items) if (x.complete) x]..sort((a, b) => (b.review?.at ?? b.date).compareTo(a.review?.at ?? a.date));

  /// En çok kontrol bekleyen ders.
  MistakeSubject? get worstSubject {
    final l = [for (final x in subjects.values) if (x.left > 0) x]..sort((a, b) => b.left.compareTo(a.left));
    return l.firstOrNull;
  }

  /// En sık neden.
  String? get topReason {
    if (reasons.isEmpty) return null;
    final l = reasons.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return l.first.value > 0 ? l.first.key : null;
  }
}

/// Denemenin yanlış ve boşu (girilen bölümlerden).
(int wrong, int blank) examMistakes(MockExam m) {
  final secs = {for (final x in m.kind == 'TYT' ? tytSections : aytSections) x.key: x};
  var w = 0, b = 0;
  for (final e in m.scores.entries) {
    w += e.value.wrong;
    final sec = secs[e.key];
    if (sec != null) b += math.max(0, e.value.blank(sec.count));
  }
  return (w, b);
}

MistakeReport buildMistakes(AppState s, {DateTime? now}) {
  final r = MistakeReport._();
  final t0 = dayOf(now ?? DateTime.now());
  final week0 = planWeekStart(s, t0);
  void count(MistakeItem x) {
    r.items.add(x);
    r.wrong += x.wrong;
    r.blank += x.blank;
    r.todo += x.todo;
    r.done += x.done;
    if (x.isExam) {
      r.examTodo += x.todo;
      r.examDone += x.done;
    }
    final d = dayOf(x.date);
    if (!d.isBefore(week0)) {
      r.weekTodo += x.todo;
      r.weekDone += x.done;
    }
    if (d == t0) {
      r.todayTodo += x.todo;
      r.todayDone += x.done;
    }
    final rv = x.review;
    if (rv != null && x.todo > 0) {
      // Bir kalemin nedenleri yanlış + boşundan fazla sayılmaz.
      var room = x.todo;
      for (final k in mistakeReasons.keys) {
        final n = math.min(rv.why[k] ?? 0, room);
        if (n <= 0) continue;
        r.reasons[k] = (r.reasons[k] ?? 0) + n;
        room -= n;
      }
    }
  }

  for (final l in s.logs) {
    if (l.questions <= 0 && l.correct + l.wrong <= 0) continue;
    final topic = s.curriculum.topicById[l.topicId];
    final sub = topic?.subject ?? s.curriculum.subjectById[l.subjectId];
    if (l.correct + l.wrong == 0) {
      r.ungraded.add(l);
      continue;
    }
    final q = math.max(l.questions, l.correct + l.wrong);
    final blank = q - l.correct - l.wrong;
    final x = MistakeItem(
      id: l.id,
      date: l.date,
      title: topic?.name ?? sub?.fullName ?? 'Serbest çalışma',
      subtitle: sub?.name ?? '',
      color: sub?.color ?? _grey,
      questions: q,
      correct: l.correct,
      wrong: l.wrong,
      blank: blank,
      log: l,
      subjectId: sub?.id,
      review: s.reviews[l.id],
    );
    if (sub != null) {
      final a = r.subjects.putIfAbsent(sub.id, () => MistakeSubject(sub.id, sub.fullName, sub.color));
      a.questions += q;
      a.correct += l.correct;
      a.wrong += l.wrong;
      a.blank += blank;
      a.done += x.done;
      a.logs++;
    }
    if (x.todo > 0) count(x);
  }
  for (final m in s.mockExams) {
    final (w, b) = examMistakes(m);
    if (w + b <= 0) continue;
    count(MistakeItem(
      id: m.id,
      date: m.date,
      title: m.name.trim().isEmpty ? '${m.kind} denemesi' : '${m.kind} • ${m.name.trim()}',
      subtitle: 'Deneme • net ${fmtNet(m.net)}',
      color: _examColor,
      questions: m.correct + w + b,
      correct: m.correct,
      wrong: w,
      blank: b,
      exam: m,
      review: s.reviews[m.id],
    ));
  }
  r.ungraded.sort((a, b) => b.date.compareTo(a.date));
  return r;
}
