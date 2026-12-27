// Okul ve dershane ders saatleri: derste geçen süre kendi çalışmandan ayrı tutulur.
// Günlük hedefe sayılmaz; ay sonunda "derste ne kadar gördüm, kendim ne kadar çalıştım" için.

import 'dictation.dart' show matchStudyText;
import 'state.dart';
import 'util.dart';

class ClassLesson {
  ClassLesson({
    required this.id,
    required this.date,
    required this.place,
    required this.subject,
    this.subjectKey,
    this.topicId,
    this.topic = '',
    this.count = 1,
    this.minutes = 40,
    this.rating = 0,
    this.questions = 0,
    this.note = '',
  });

  final String id;
  final DateTime date;

  /// 'okul' | 'dershane'
  final String place;

  /// Görünen ders adı ("Matematik", "İngilizce").
  final String subject;

  /// Sınav dersi kısaltması (mat, fiz, kim, biy, tur, edb, tar, cog, fel, din); okul dersi (İngilizce) ise null.
  final String? subjectKey;
  final String? topicId;
  final String topic;
  final int count;
  final int minutes;

  /// 0 söylenmedi, 1 boşa geçti, 2 idare eder, 3 verimli.
  int rating;
  final int questions;
  final String note;

  factory ClassLesson.fromJson(Map<String, dynamic> j) => ClassLesson(
        id: j['id'] as String,
        date: DateTime.parse(j['d'] as String),
        place: (j['p'] ?? 'okul') as String,
        subject: (j['s'] ?? '') as String,
        subjectKey: j['sk'] as String?,
        topicId: j['tp'] as String?,
        topic: (j['t'] ?? '') as String,
        count: (j['c'] ?? 1) as int,
        minutes: (j['m'] ?? 40) as int,
        rating: (j['r'] ?? 0) as int,
        questions: (j['q'] ?? 0) as int,
        note: (j['n'] ?? '') as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'd': date.toIso8601String(),
        'p': place,
        's': subject,
        if (subjectKey != null) 'sk': subjectKey,
        if (topicId != null) 'tp': topicId,
        if (topic.isNotEmpty) 't': topic,
        'c': count,
        'm': minutes,
        if (rating != 0) 'r': rating,
        if (questions != 0) 'q': questions,
        if (note.isNotEmpty) 'n': note,
      };
}

const ratingNames = ['', 'Boşa geçti', 'İdare eder', 'Verimli'];

const _subjectNames = {
  'mat': 'Matematik',
  'fiz': 'Fizik',
  'kim': 'Kimya',
  'biy': 'Biyoloji',
  'tur': 'Türkçe',
  'edb': 'Edebiyat',
  'tar': 'Tarih',
  'cog': 'Coğrafya',
  'fel': 'Felsefe',
  'din': 'Din Kültürü',
};

String subjectLabel(String? key, String fallback) => _subjectNames[key] ?? fallback;

// ---------------------------------------------------------------------------
// Gemini istemleri
// ---------------------------------------------------------------------------

const _format = '''Tarih: GG.AA.YYYY
Yer: Okul
- Matematik | 2 ders | Trigonometri, toplam-fark formülleri | verimli | 15 soru | not
- Fizik | 1 ders | Çembersel hareket | idare eder | 0 soru |
- İngilizce | 2 ders | Reading | boşa geçti | 0 soru | öğretmen yoktu''';

const _rules = '''Kurallar:
- Her ders ayrı satırda, başında "- ", alanlar " | " ile ayrılır: ders | kaç ders (ya da "50 dk") | işlenen konu | verim | soru sayısı | kısa not.
- Ders adlarını şöyle yaz: Matematik, Geometri, Fizik, Kimya, Biyoloji, Türkçe, Edebiyat, Tarih, Coğrafya, Felsefe, Din Kültürü, İngilizce, Beden Eğitimi, Rehberlik…
- Verim yalnızca şunlardan biri: verimli, idare eder, boşa geçti. Söylenmediyse boş bırak.
- Aynı dersin peş peşe saatlerini tek satırda topla ("2 ders").
- Boş geçen dersi (öğretmen gelmedi, film izlendi) "boşa geçti" yaz; o derste kendi çalıştığı bir şey varsa notta söyle.
- Başka hiçbir açıklama, başlık ya da süsleme ekleme; yalnız bu biçim.''';

/// Okul: öğrenci istemi yapıştırır, altına kendi cümleleriyle (sesle) gününü anlatır.
String schoolVoicePrompt(DateTime day) => '''Ben 11. sınıf öğrencisiyim. Bu mesajın altına bugünkü okul günümü kendi cümlelerimle anlatacağım (sesle yazdırıyorum, dağınık olabilir). Anlattıklarımı AŞAĞIDAKİ BİÇİME çevir:

${_format.replaceFirst('GG.AA.YYYY', _d(day))}

$_rules
- Tarihi ben söylemezsem ${_d(day)} yaz. Yer: Okul.

Okul günüm:
''';

/// Dershane: ders programının fotoğrafı (ya da o günün listesi).
String dershanePhotoPrompt(DateTime day) => '''Bu fotoğraf dershanemin ders programı. ${_d(day)} ${_weekday(day)} günündeki dersleri AŞAĞIDAKİ BİÇİMDE yaz (fotoğrafta tarih ya da gün sütunu varsa yalnız o günü al; haftalık programsa her gün için ayrı "Tarih:" bloğu yaz):

${_format.replaceFirst('GG.AA.YYYY', _d(day)).replaceFirst('Yer: Okul', 'Yer: Dershane')}

$_rules
- Yer: Dershane. Verim ve soru sayısını fotoğraftan bilemezsin, boş bırak; ben altına eklersem onları da işle.

Eklemek istediklerim (verim, konu, soru):
''';

String _d(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
String _weekday(DateTime d) => const ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'][d.weekday - 1];

// ---------------------------------------------------------------------------
// Yapıştırılan metni okuma
// ---------------------------------------------------------------------------

class LessonDay {
  LessonDay(this.day, this.place, this.lessons);
  final DateTime day;
  final String place;
  final List<ClassLesson> lessons;
}

final _dateRe = RegExp(r'(\d{1,2})[./-](\d{1,2})(?:[./-](\d{2,4}))?');

int _rating(String f) {
  if (RegExp(r'bosa|bos gec|verimsiz|kotu|bos$').hasMatch(f)) return 1;
  if (RegExp(r'idare|orta|normal|eh').hasMatch(f)) return 2;
  if (RegExp(r'verimli|iyi|guzel|super|harika|cok iyi').hasMatch(f)) return 3;
  return 0;
}

/// "Tarih:", "Yer:" başlıkları ve "- ders | 2 ders | konu | verim | soru | not" satırları.
List<LessonDay> parseLessonsText(String text, AppState s, {required DateTime day, String place = 'okul'}) {
  final out = <LessonDay>[];
  var curDay = dayOf(day);
  var curPlace = place;
  LessonDay? cur;
  LessonDay open() {
    if (cur != null && sameDay(cur!.day, curDay) && cur!.place == curPlace) return cur!;
    cur = out.where((x) => sameDay(x.day, curDay) && x.place == curPlace).firstOrNull;
    if (cur == null) {
      cur = LessonDay(curDay, curPlace, []);
      out.add(cur!);
    }
    return cur!;
  }

  for (final raw in text.split('\n')) {
    var line = raw.trim().replaceAll('**', '');
    if (line.isEmpty || line.startsWith('```')) continue;
    final f = fold(line);
    if (f.startsWith('tarih')) {
      final m = _dateRe.firstMatch(line);
      if (m != null) {
        final y = m[3] == null ? day.year : (m[3]!.length == 2 ? 2000 + int.parse(m[3]!) : int.parse(m[3]!));
        final mo = int.parse(m[2]!), d = int.parse(m[1]!);
        if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) curDay = DateTime(y, mo, d);
      }
      continue;
    }
    if (f.startsWith('yer')) {
      curPlace = f.contains('dershane') || f.contains('kurs') || f.contains('etut') ? 'dershane' : 'okul';
      continue;
    }
    if (!RegExp(r'^[-•*·]').hasMatch(line) && !line.contains('|')) continue;
    line = line.replaceFirst(RegExp(r'^[-•*·]+\s*'), '');
    final parts = [for (final x in line.split('|')) x.trim()];
    if (parts.isEmpty || parts.first.isEmpty) continue;
    final subj = parts.first;
    var count = 0, minutes = 0, rating = 0, questions = 0;
    var topic = '';
    final notes = <String>[];
    for (final x in parts.skip(1)) {
      final g = fold(x);
      if (g.isEmpty) continue;
      final dk = RegExp(r'^(\d+)\s*(?:dk|dakika)').firstMatch(g);
      final ders = RegExp(r'^(\d+)\s*(?:ders|saat)').firstMatch(g);
      final soru = RegExp(r'^(\d+)\s*soru').firstMatch(g);
      if (dk != null && minutes == 0) {
        minutes = int.parse(dk[1]!);
      } else if (ders != null && count == 0) {
        count = int.parse(ders[1]!);
      } else if (soru != null) {
        questions = int.parse(soru[1]!);
      } else if (rating == 0 && _rating(g) != 0 && g.length <= 20) {
        rating = _rating(g);
      } else if (topic.isEmpty && x != '-') {
        topic = x;
      } else if (x != '-') {
        notes.add(x);
      }
    }
    if (count == 0) count = minutes > 0 ? (minutes / s.settings.lessonMin).round().clamp(1, 12) : 1;
    if (minutes == 0) minutes = count * s.settings.lessonMin;
    final m = matchStudyText(s, '$subj ${topic.isEmpty ? '' : topic}', exam: 'ayt');
    final sk = fold(subj).contains('geometri') ? 'mat' : m.subjectKey;
    open().lessons.add(ClassLesson(
          id: newId(),
          date: curDay,
          place: curPlace,
          subject: subj,
          subjectKey: sk,
          topicId: topic.isEmpty ? null : m.topic?.id,
          topic: topic,
          count: count,
          minutes: minutes,
          rating: rating,
          questions: questions,
          note: notes.join(' • '),
        ));
  }
  return [for (final d in out) if (d.lessons.isNotEmpty) d];
}

// ---------------------------------------------------------------------------
// Özetler
// ---------------------------------------------------------------------------

class SubjectHours {
  SubjectHours(this.label, this.key);
  final String label;
  final String? key;
  int classMin = 0, selfMin = 0, goodMin = 0, wastedMin = 0, ratedMin = 0;
}

/// Ders başına: derste geçen süre, kendi çalışman, verimli / boşa giden dersler.
List<SubjectHours> hoursBetween(AppState s, DateTime from, DateTime to) {
  final map = <String, SubjectHours>{};
  for (final l in s.lessons) {
    final d = dayOf(l.date);
    if (d.isBefore(from) || d.isAfter(to)) continue;
    final label = subjectLabel(l.subjectKey, l.subject);
    final h = map.putIfAbsent(l.subjectKey ?? 'x:${fold(l.subject)}', () => SubjectHours(label, l.subjectKey));
    h.classMin += l.minutes;
    if (l.rating > 0) h.ratedMin += l.minutes;
    if (l.rating == 3) h.goodMin += l.minutes;
    if (l.rating == 1) h.wastedMin += l.minutes;
  }
  for (final l in s.logs) {
    final d = dayOf(l.date);
    if (d.isBefore(from) || d.isAfter(to)) continue;
    final sid = l.subjectId ?? s.curriculum.topicById[l.topicId]?.unit.subject.id;
    if (sid == null) continue;
    final key = sid.split('-').last;
    final h = map.putIfAbsent(key, () => SubjectHours(subjectLabel(key, key), key));
    h.selfMin += l.minutes;
  }
  final out = map.values.toList()..sort((a, b) => (b.classMin + b.selfMin).compareTo(a.classMin + a.selfMin));
  return out;
}

extension LessonState on AppState {
  List<ClassLesson> lessonsOn(DateTime day, {String? place}) =>
      [for (final l in lessons) if (sameDay(l.date, day) && (place == null || l.place == place)) l];
}
