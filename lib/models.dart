import 'dart:ui' show Color;

import 'daily.dart' show DailyMinCfg;

// ---------------------------------------------------------------------------
// Müfredat (konu ağacı)
// ---------------------------------------------------------------------------

class Curriculum {
  Curriculum(this.title, this.exams, {this.aliases = const {}}) {
    for (final e in exams) {
      for (final s in e.subjects) {
        s.exam = e;
        subjectById[s.id] = s;
        for (final u in s.units) {
          u.subject = s;
          for (final t in u.topics) {
            t.unit = u;
            topicById[t.id] = t;
          }
        }
      }
    }
  }

  final String title;
  final List<ExamType> exams;

  /// Eski konu kimliği -> yeni konu kimliği (konu ağacı yenilenince ilerlemeyi taşımak için).
  final Map<String, String> aliases;
  final Map<String, Subject> subjectById = {};
  final Map<String, Topic> topicById = {};

  factory Curriculum.fromJson(Map<String, dynamic> j) => Curriculum(
        (j['title'] ?? 'Konu Listesi') as String,
        [for (final e in (j['exams'] as List)) ExamType.fromJson(e)],
        aliases: {
          for (final e in ((j['aliases'] ?? const {}) as Map).entries) e.key as String: e.value as String,
        },
      );

  Map<String, dynamic> toJson() => {
        'version': 2,
        'title': title,
        'exams': [for (final e in exams) e.toJson()],
        if (aliases.isNotEmpty) 'aliases': aliases,
      };

  /// Kimliği (eski kimlikler dahil) konuya çevirir.
  String? resolveTopicId(String id) {
    if (topicById.containsKey(id)) return id;
    final a = aliases[id];
    return a != null && topicById.containsKey(a) ? a : null;
  }

  ExamType? exam(String id) {
    for (final e in exams) {
      if (e.id == id) return e;
    }
    return null;
  }
}

class ExamType {
  ExamType(this.id, this.name, this.stage, this.subjects);
  final String id;
  final String name;
  final String stage;
  final List<Subject> subjects;

  factory ExamType.fromJson(Map<String, dynamic> j) => ExamType(
        j['id'],
        j['name'],
        j['stage'] ?? '',
        [for (final s in (j['subjects'] as List)) Subject.fromJson(s)],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'stage': stage,
        'subjects': [for (final s in subjects) s.toJson()],
      };
}

class Subject {
  Subject({
    required this.id,
    required this.name,
    required this.short,
    required this.colorHex,
    required this.minutes,
    required this.questions,
    required this.fields,
    required this.units,
  });

  final String id;
  final String name;
  final String short;
  final String colorHex;
  final int minutes;
  final int questions;
  final List<String> fields;
  final List<Unit> units;
  late ExamType exam;

  Color get color => Color(int.parse('FF$colorHex', radix: 16));

  Iterable<Topic> get topics sync* {
    for (final u in units) {
      yield* u.topics;
    }
  }

  int get topicCount => units.fold(0, (a, u) => a + u.topics.length);

  String get fullName => '${exam.name} $name';

  factory Subject.fromJson(Map<String, dynamic> j) => Subject(
        id: j['id'],
        name: j['name'],
        short: j['short'] ?? (j['name'] as String).substring(0, 3).toUpperCase(),
        colorHex: (j['color'] ?? '8B5CF6') as String,
        minutes: (j['minutes'] ?? 50) as int,
        questions: (j['questions'] ?? 30) as int,
        fields: [for (final f in (j['fields'] ?? const [])) f as String],
        units: [for (final u in (j['units'] as List)) Unit.fromJson(u)],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'short': short,
        'color': colorHex,
        'minutes': minutes,
        'questions': questions,
        'fields': fields,
        'units': [for (final u in units) u.toJson()],
      };
}

/// Öğretim programındaki bir öğrenme çıktısı (kazanım), ör. FİZ.11.1.1.
class Kazanim {
  const Kazanim(this.code, this.text);
  final String code;
  final String text;

  static List<Kazanim> listFrom(dynamic j) => [
        for (final o in (j ?? const []) as List) Kazanim(o[0] as String, o[1] as String),
      ];

  List toJson() => [code, text];
}

/// Tema / ünite.
class Unit {
  Unit(this.grade, this.no, this.name, this.topics, {this.hours, this.outcomes = const []});
  final int grade;
  final int no;
  final String name;
  final List<Topic> topics;

  /// Programdaki ders saati.
  final int? hours;

  /// Belirli bir konuya bağlanmamış, temanın geneline ait kazanımlar.
  final List<Kazanim> outcomes;
  late Subject subject;

  String get gradeLabel => grade == 0 ? 'Genel' : '$grade. Sınıf';

  int get outcomeCount => outcomes.length + topics.fold(0, (a, t) => a + t.outcomes.length);

  factory Unit.fromJson(Map<String, dynamic> j) => Unit(
        (j['grade'] ?? 0) as int,
        (j['no'] ?? 1) as int,
        j['name'],
        [for (final t in (j['topics'] as List)) Topic.fromJson(t)],
        hours: j['hours'] as int?,
        outcomes: Kazanim.listFrom(j['outcomes']),
      );

  Map<String, dynamic> toJson() => {
        'grade': grade,
        'no': no,
        'name': name,
        if (hours != null) 'hours': hours,
        if (outcomes.isNotEmpty) 'outcomes': [for (final o in outcomes) o.toJson()],
        'topics': [for (final t in topics) t.toJson()],
      };
}

class Topic {
  Topic(this.id, this.code, this.name, {this.minutes, this.questions, this.outcomes = const []});
  final String id;
  final String code;
  final String name;
  final int? minutes;
  final int? questions;

  /// Bu konuya bağlı kazanımlar (öğrenme çıktıları).
  final List<Kazanim> outcomes;
  late Unit unit;

  Subject get subject => unit.subject;

  factory Topic.fromJson(Map<String, dynamic> j) => Topic(
        j['id'],
        j['code'] ?? '',
        j['name'],
        minutes: j['minutes'] as int?,
        questions: j['questions'] as int?,
        outcomes: Kazanim.listFrom(j['outcomes']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        if (minutes != null) 'minutes': minutes,
        if (questions != null) 'questions': questions,
        if (outcomes.isNotEmpty) 'outcomes': [for (final o in outcomes) o.toJson()],
      };
}

// ---------------------------------------------------------------------------
// Kullanıcı verisi
// ---------------------------------------------------------------------------

enum TopicStatus { none, studying, done }

/// Seviye adları (0–4).
const levelNames = ['Hiç bilmiyorum', 'Duydum', 'Temel', 'Orta', 'Zor da yaparım'];
const levelShort = ['Hiç', 'Duydum', 'Temel', 'Orta', 'Zor'];

/// 10 soruluk mini testten seviye.
int levelFromTest(int correct, [int total = 10]) {
  final r = total <= 0 ? 0 : correct / total;
  return r >= .9 ? 4 : r >= .7 ? 3 : r >= .5 ? 2 : r >= .2 ? 1 : 0;
}

class TopicProgress {
  TopicProgress({
    this.status = TopicStatus.none,
    this.targetMinutes,
    this.targetQuestions,
    this.note = '',
    this.doneAt,
    this.reviewStage = 0,
    this.nextReview,
    this.level,
    this.levelAt,
    Set<int>? checks,
    Map<String, int>? kz,
    Map<int, double>? qz,
    this.qzAt,
    this.video = '',
    this.videoTitle = '',
    this.videoMin,
  })  : checks = checks ?? {},
        kz = kz ?? {},
        qz = qz ?? {};

  /// Konu testinden: kontrol listesi maddesi → 0–1 puan. Doluysa yüzde buradan hesaplanır.
  final Map<int, double> qz;
  DateTime? qzAt;

  /// Kendi ölçtüğün seviye: 0 hiç, 1 duydum, 2 temel, 3 orta, 4 zor/çıkmış. null = ölçülmedi.
  int? level;
  DateTime? levelAt;

  /// Kazanım kodu → 0 bilmiyorum, 1 emin değilim, 2 biliyorum.
  final Map<String, int> kz;

  /// Bu konu için seçtiğin anlatım videosu (link, ad, dakika).
  String video;
  String videoTitle;
  int? videoMin;

  TopicStatus status;
  int? targetMinutes;
  int? targetQuestions;
  String note;
  DateTime? doneAt;
  int reviewStage;
  DateTime? nextReview;

  /// Kontrol listesinde işaretlenen maddelerin sırası.
  final Set<int> checks;

  bool get isEmpty =>
      status == TopicStatus.none &&
      targetMinutes == null &&
      targetQuestions == null &&
      note.isEmpty &&
      checks.isEmpty &&
      level == null &&
      kz.isEmpty &&
      qz.isEmpty &&
      video.isEmpty;

  factory TopicProgress.fromJson(Map<String, dynamic> j) => TopicProgress(
        status: TopicStatus.values[(j['s'] ?? 0) as int],
        targetMinutes: j['tm'] as int?,
        targetQuestions: j['tq'] as int?,
        note: (j['n'] ?? '') as String,
        doneAt: _date(j['da']),
        reviewStage: (j['rs'] ?? 0) as int,
        nextReview: _date(j['nr']),
        checks: {for (final c in (j['ck'] ?? const [])) c as int},
        level: j['lv'] as int?,
        levelAt: _date(j['la']),
        kz: {for (final e in ((j['kz'] ?? const {}) as Map).entries) e.key as String: (e.value as num).toInt()},
        qz: {for (final e in ((j['qz'] ?? const {}) as Map).entries) int.parse('${e.key}'): (e.value as num).toDouble()},
        qzAt: _date(j['qa']),
        video: (j['v'] ?? '') as String,
        videoTitle: (j['vt'] ?? '') as String,
        videoMin: j['vm'] as int?,
      );

  Map<String, dynamic> toJson() => {
        's': status.index,
        if (targetMinutes != null) 'tm': targetMinutes,
        if (targetQuestions != null) 'tq': targetQuestions,
        if (note.isNotEmpty) 'n': note,
        if (doneAt != null) 'da': doneAt!.toIso8601String(),
        if (reviewStage != 0) 'rs': reviewStage,
        if (nextReview != null) 'nr': nextReview!.toIso8601String(),
        if (checks.isNotEmpty) 'ck': (checks.toList()..sort()),
        if (level != null) 'lv': level,
        if (levelAt != null) 'la': levelAt!.toIso8601String(),
        if (kz.isNotEmpty) 'kz': kz,
        if (qz.isNotEmpty) 'qz': {for (final e in qz.entries) '${e.key}': double.parse(e.value.toStringAsFixed(3))},
        if (qzAt != null) 'qa': qzAt!.toIso8601String(),
        if (video.isNotEmpty) 'v': video,
        if (videoTitle.isNotEmpty) 'vt': videoTitle,
        if (videoMin != null) 'vm': videoMin,
      };
}

/// Bir konunun rehberi: ön bilgi, derste dikkat, hocaya sor, kontrol listesi.
class TopicGuide {
  const TopicGuide({
    this.summary = '',
    this.prereqs = const [],
    this.listen = const [],
    this.ask = const [],
    this.checklist = const [],
    this.pitfalls = const [],
  });

  final String summary;
  final List<String> prereqs;
  final List<String> listen;
  final List<String> ask;
  final List<String> checklist;
  final List<String> pitfalls;

  static List<String> _l(dynamic v) => [for (final x in (v ?? const [])) x as String];

  factory TopicGuide.fromJson(Map<String, dynamic> j) => TopicGuide(
        summary: (j['ozet'] ?? '') as String,
        prereqs: _l(j['on']),
        listen: _l(j['dinle']),
        ask: _l(j['sor']),
        checklist: _l(j['madde']),
        pitfalls: _l(j['tuzak']),
      );
}

/// Rehberi yazılmamış konular için genel çalışma adımları.
const genericChecklist = [
  'Konu anlatımını izledim / okudum',
  'Konunun özetini kendi cümlelerimle çıkardım',
  'Başlangıç seviyesi soru çözdüm',
  'Orta seviye soru çözdüm',
  'Yanlışlarımı inceleyip not aldım',
  'Zor seviye ve çıkmış soru çözdüm',
];

/// Rehberi ve kazanımı olmayan konu için soruyla ölçülebilen basamaklar.
List<String> skillLadder(String topic) => [
      '$topic: temel kavramları ve tanımları biliyorum',
      'Kolay (temel) soruları çözebiliyorum',
      'Orta seviye soruları çözebiliyorum',
      'Zor, yorum ya da çok adım gerektiren soruları çözebiliyorum',
      'Çeldiricileri ve sık yapılan hataları fark edebiliyorum',
    ];

/// "Okulda bu hafta" kaydı: hoca hangi konuda.
class SchoolMark {
  SchoolMark(this.topicId, this.since);
  final String topicId;
  final DateTime since;

  factory SchoolMark.fromJson(Map<String, dynamic> j) =>
      SchoolMark(j['t'] as String, DateTime.parse(j['d'] as String));

  Map<String, dynamic> toJson() => {'t': topicId, 'd': since.toIso8601String()};
}

/// Bir çalışma oturumu kaydı (çözülen soru, süre).
class StudyLog {
  StudyLog({
    required this.id,
    required this.date,
    this.topicId,
    this.subjectId,
    this.minutes = 0,
    this.questions = 0,
    this.correct = 0,
    this.wrong = 0,
    this.kind = '',
    this.kazanim,
    this.mood,
    this.rating,
    this.note = '',
    this.place = '',
  });

  final String id;
  final DateTime date;
  final String? topicId;
  final String? subjectId;
  final int minutes;
  final int questions;
  final int correct;
  final int wrong;

  /// Kronometre bölümü: 'video' konu videosu, 'vsoru' videodan soru, 'kitap' kendi kitabım/PDF, '' diğer.
  final String kind;

  /// Seçilen kazanım kodu.
  final String? kazanim;

  /// Nasıl hissediyorum (1–5) ve süreyi iyi değerlendirdim mi (1–4).
  final int? mood, rating;

  /// Kısa not (kronometre kaydı).
  final String note;

  /// Nerede çalışıldı: 'okul', 'ev', 'dershane', 'kurs', 'kutuphane' ya da '' (söylenmedi).
  final String place;

  factory StudyLog.fromJson(Map<String, dynamic> j) => StudyLog(
        id: j['id'],
        date: DateTime.parse(j['d']),
        topicId: j['t'] as String?,
        subjectId: j['sb'] as String?,
        minutes: (j['m'] ?? 0) as int,
        questions: (j['q'] ?? 0) as int,
        correct: (j['c'] ?? 0) as int,
        wrong: (j['w'] ?? 0) as int,
        kind: (j['k'] ?? '') as String,
        kazanim: j['kz'] as String?,
        mood: j['mo'] as int?,
        rating: j['ev'] as int?,
        note: (j['no'] ?? '') as String,
        place: (j['pl'] ?? '') as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'd': date.toIso8601String(),
        if (topicId != null) 't': topicId,
        if (subjectId != null) 'sb': subjectId,
        'm': minutes,
        'q': questions,
        'c': correct,
        'w': wrong,
        if (kind.isNotEmpty) 'k': kind,
        if (kazanim != null) 'kz': kazanim,
        if (mood != null) 'mo': mood,
        if (rating != null) 'ev': rating,
        if (note.isNotEmpty) 'no': note,
        if (place.isNotEmpty) 'pl': place,
      };
}

/// Yanlış kontrolü: bir çalışma kaydının ya da denemenin yanlış + boş sorularından kaçını kontrol
/// ettin, neden yanlış yaptın, ne öğrendin. Kayıttan ayrı, kayıt kimliğiyle tutulur.
class WrongReview {
  WrongReview({this.done = 0, Map<String, int>? why, this.note = '', DateTime? at})
      : why = why ?? {},
        at = at ?? DateTime.now();

  /// Kontrol edilen yanlış / boş soru sayısı.
  int done;

  /// Neden yanlış: 'bilgi', 'islem', 'dikkat', 'sure' → soru sayısı.
  final Map<String, int> why;

  /// Ne öğrendin (kısa not).
  String note;

  /// Son değişiklik: iki cihaz birleşirken en son değiştirilen kalır.
  DateTime at;

  int get whyTotal => why.values.fold(0, (a, b) => a + b);

  factory WrongReview.fromJson(Map<String, dynamic> j) => WrongReview(
        done: ((j['n'] ?? 0) as num).toInt(),
        why: {for (final e in ((j['y'] ?? const <String, dynamic>{}) as Map).entries) '${e.key}': (e.value as num).toInt()},
        note: (j['no'] ?? '') as String,
        at: DateTime.tryParse('${j['at'] ?? ''}'),
      );

  Map<String, dynamic> toJson() => {
        'n': done,
        if (why.isNotEmpty) 'y': {for (final e in why.entries) if (e.value > 0) e.key: e.value},
        if (note.isNotEmpty) 'no': note,
        'at': at.toIso8601String(),
      };
}

enum TaskKind { study, review, mixed, exam, custom }

class PlanTask {
  PlanTask({
    required this.id,
    required this.date,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.subjectId,
    this.topicIds = const [],
    this.minutes = 0,
    this.questions = 0,
    this.done = false,
    this.auto = true,
    this.stepSec = const [],
    this.stepIndex = 0,
    this.runStart,
    this.solved = 0,
  });

  /// Oturum takibi: adım başına harcanan saniye, şu anki adım, çalışan kronometrenin
  /// başlangıcı (null: durdu) ve oturumda sayılan soru.
  List<int> stepSec;
  int stepIndex;
  DateTime? runStart;
  int solved;

  /// Görevde geçen toplam süre (saniye), çalışan kronometre dahil.
  int get spentSec =>
      stepSec.fold(0, (a, b) => a + b) + (runStart == null ? 0 : DateTime.now().difference(runStart!).inSeconds);
  bool get running => runStart != null;

  final String id;
  DateTime date;
  final TaskKind kind;
  String title;
  String subtitle;
  final String? subjectId;
  final List<String> topicIds;
  int minutes;
  int questions;
  bool done;
  final bool auto;

  factory PlanTask.fromJson(Map<String, dynamic> j) => PlanTask(
        id: j['id'],
        date: DateTime.parse(j['d']),
        kind: TaskKind.values[(j['k'] ?? 0) as int],
        title: j['ti'],
        subtitle: (j['st'] ?? '') as String,
        subjectId: j['sb'] as String?,
        topicIds: [for (final t in (j['tp'] ?? const [])) t as String],
        minutes: (j['m'] ?? 0) as int,
        questions: (j['q'] ?? 0) as int,
        done: (j['dn'] ?? false) as bool,
        auto: (j['a'] ?? true) as bool,
        stepSec: [for (final x in (j['ss'] ?? const [])) x as int],
        stepIndex: (j['si'] ?? 0) as int,
        runStart: j['rs'] == null ? null : DateTime.parse(j['rs'] as String),
        solved: (j['sq'] ?? 0) as int,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'd': date.toIso8601String(),
        'k': kind.index,
        'ti': title,
        if (subtitle.isNotEmpty) 'st': subtitle,
        if (subjectId != null) 'sb': subjectId,
        if (topicIds.isNotEmpty) 'tp': topicIds,
        'm': minutes,
        'q': questions,
        if (done) 'dn': true,
        if (!auto) 'a': false,
        if (stepSec.isNotEmpty) 'ss': stepSec,
        if (stepIndex > 0) 'si': stepIndex,
        if (runStart != null) 'rs': runStart!.toIso8601String(),
        if (solved > 0) 'sq': solved,
      };
}

/// Senin seçtiğin çalışma: "bugün 1 saat türev", "cuma 2 saat organik kimya".
/// Uygulama atamaz; sen koyarsın. O günün kayıtları (sesle/elle/kronometre) bunu doldurur.
class StudyPick {
  StudyPick({
    required this.id,
    required this.date,
    this.subjectId,
    this.topicId,
    this.minutes = 60,
    this.note = '',
    this.runStart,
    this.closed = false,
    this.detail = '',
    this.logId,
  });

  final String id;
  DateTime date;
  String? subjectId;
  String? topicId;

  /// Ayırmak istediğin süre (dakika).
  int minutes;

  /// Kitap/sayfa gibi kısa not.
  String note;

  /// Çalışan kronometrenin başlangıcı (null: durdu).
  DateTime? runStart;

  /// Elle "tamam" dendi.
  bool closed;

  /// Söylediğin ayrıntı: "üçgenler konusunda şu videoyu izle".
  String detail;

  /// Tik atılınca yazılan kayıt (tik geri alınırsa silinir).
  String? logId;

  bool get running => runStart != null;
  bool get free => subjectId == null && topicId == null;

  factory StudyPick.fromJson(Map<String, dynamic> j) => StudyPick(
        id: j['id'] as String,
        date: DateTime.parse(j['d'] as String),
        subjectId: j['sb'] as String?,
        topicId: j['t'] as String?,
        minutes: (j['m'] ?? 60) as int,
        note: (j['n'] ?? '') as String,
        runStart: j['rs'] == null ? null : DateTime.tryParse(j['rs'] as String),
        closed: (j['ok'] ?? false) as bool,
        detail: (j['dt'] ?? '') as String,
        logId: j['lg'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'd': date.toIso8601String(),
        if (subjectId != null) 'sb': subjectId,
        if (topicId != null) 't': topicId,
        'm': minutes,
        if (note.isNotEmpty) 'n': note,
        if (runStart != null) 'rs': runStart!.toIso8601String(),
        if (closed) 'ok': true,
        if (detail.isNotEmpty) 'dt': detail,
        if (logId != null) 'lg': logId,
      };
}

/// Denemedeki bir bölüm (ör. TYT Türkçe 40 soru).
class ExamSection {
  const ExamSection(this.key, this.name, this.count);
  final String key;
  final String name;
  final int count;
}

const tytSections = [
  ExamSection('tur', 'Türkçe', 40),
  ExamSection('sos', 'Sosyal Bilimler', 20),
  ExamSection('mat', 'Temel Matematik', 40),
  ExamSection('fen', 'Fen Bilimleri', 20),
];

const aytSections = [
  ExamSection('mat', 'Matematik', 40),
  ExamSection('fiz', 'Fizik', 14),
  ExamSection('kim', 'Kimya', 13),
  ExamSection('biy', 'Biyoloji', 13),
  ExamSection('edb', 'Edebiyat', 24),
  ExamSection('tar1', 'Tarih-1', 10),
  ExamSection('cog1', 'Coğrafya-1', 6),
  ExamSection('tar2', 'Tarih-2', 11),
  ExamSection('cog2', 'Coğrafya-2', 11),
  ExamSection('fel', 'Felsefe Grubu', 12),
  ExamSection('din', 'Din Kültürü', 6),
];

const fieldSections = {
  'SAY': ['mat', 'fiz', 'kim', 'biy'],
  'EA': ['mat', 'edb', 'tar1', 'cog1'],
  'SÖZ': ['edb', 'tar1', 'cog1', 'tar2', 'cog2', 'fel', 'din'],
  'DİL': <String>[],
};

List<ExamSection> sectionsFor(String kind, String field) {
  if (kind == 'TYT') return tytSections;
  final keys = fieldSections[field] ?? fieldSections['SAY']!;
  return [for (final s in aytSections) if (keys.contains(s.key)) s];
}

/// Deneme bölümlerinin ders id'leri: yanlış konu listesini buradan çıkarırız.
const sectionSubjects = {
  'TYT': {
    'tur': ['tyt-tur'],
    'sos': ['tyt-tar', 'tyt-cog', 'tyt-fel', 'tyt-din'],
    'mat': ['tyt-mat'],
    'fen': ['tyt-fiz', 'tyt-kim', 'tyt-biy'],
  },
  'AYT': {
    'mat': ['ayt-mat'],
    'fiz': ['ayt-fiz'],
    'kim': ['ayt-kim'],
    'biy': ['ayt-biy'],
    'edb': ['ayt-edb'],
    'tar1': ['ayt-tar'],
    'cog1': ['ayt-cog'],
    'tar2': ['ayt-tar'],
    'cog2': ['ayt-cog'],
    'fel': ['ayt-fel'],
    'din': ['tyt-din'],
  },
};

class Score {
  const Score(this.correct, this.wrong, [this.total]);
  final int correct;
  final int wrong;

  /// Bu denemede bölümdeki soru sayısı (standarttan farklıysa).
  final int? total;
  double get net => correct - wrong / 4;
  int totalOr(int standard) => total ?? standard;
  int blank(int standard) => totalOr(standard) - correct - wrong;
}

class MockExam {
  MockExam({
    required this.id,
    required this.date,
    required this.kind,
    required this.name,
    required this.scores,
    this.minutes,
    Map<String, int>? missed,
    Map<String, Score>? sub,
    this.addedAt,
    this.editedAt,
    this.pdfUrl = '',
    this.videoUrl = '',
    this.fileName,
    this.fileKey,
  })  : missed = missed ?? {},
        sub = sub ?? {};

  final String id;
  DateTime date;
  String kind; // 'TYT' | 'AYT'

  /// Uygulamaya ilk girildiği an (tarihçe).
  DateTime? addedAt;

  /// Son düzenlendiği an.
  DateTime? editedAt;

  /// Sınav kitapçığının bağlantısı (Drive, kurum sitesi…).
  String pdfUrl;

  /// Video çözümün bağlantısı (YouTube…).
  String videoUrl;

  /// Bu cihaza kaydedilen sınav dosyasının adı (dosya cihazda, id ile saklanır).
  String? fileName;

  /// Cihazdaki dosyanın anahtarı.
  String? fileKey;
  String name;
  Map<String, Score> scores;
  int? minutes;

  /// Yanlış/boş yapılan konular: konu id → soru sayısı.
  final Map<String, int> missed;

  /// Alt testler (ders id → sonuç), ör. TYT Fen içinde 'tyt-fiz'. Toplam soru [Score.total]'da.
  final Map<String, Score> sub;

  /// Bölümün bu denemedeki soru sayısı.
  int countOf(ExamSection sec) => scores[sec.key]?.totalOr(sec.count) ?? sec.count;

  double get net => scores.values.fold(0.0, (a, s) => a + s.net);
  int get correct => scores.values.fold(0, (a, s) => a + s.correct);
  int get wrong => scores.values.fold(0, (a, s) => a + s.wrong);

  factory MockExam.fromJson(Map<String, dynamic> j) => MockExam(
        id: j['id'],
        date: DateTime.parse(j['d']),
        kind: j['k'],
        name: (j['n'] ?? '') as String,
        minutes: j['m'] as int?,
        scores: {
          for (final e in (j['s'] as Map<String, dynamic>).entries)
            e.key: Score((e.value[0]) as int, (e.value[1]) as int,
                (e.value as List).length > 2 ? e.value[2] as int : null),
        },
        missed: {
          for (final e in ((j['x'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) e.key: e.value as int,
        },
        addedAt: j['a'] == null ? null : DateTime.tryParse(j['a'] as String),
        editedAt: j['e'] == null ? null : DateTime.tryParse(j['e'] as String),
        pdfUrl: (j['pu'] ?? '') as String,
        videoUrl: (j['vu'] ?? '') as String,
        fileName: j['pf'] as String?,
        fileKey: j['pk'] as String?,
        sub: {
          for (final e in ((j['ss'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries)
            e.key: Score((e.value[0]) as int, (e.value[1]) as int,
                (e.value as List).length > 2 ? e.value[2] as int : null),
        },
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'd': date.toIso8601String(),
        'k': kind,
        'n': name,
        if (minutes != null) 'm': minutes,
        's': {
          for (final e in scores.entries)
            e.key: [e.value.correct, e.value.wrong, if (e.value.total != null) e.value.total],
        },
        if (missed.isNotEmpty) 'x': missed,
        if (addedAt != null) 'a': addedAt!.toIso8601String(),
        if (editedAt != null) 'e': editedAt!.toIso8601String(),
        if (pdfUrl.isNotEmpty) 'pu': pdfUrl,
        if (videoUrl.isNotEmpty) 'vu': videoUrl,
        if (fileName != null) 'pf': fileName,
        if (fileKey != null) 'pk': fileKey,
        if (sub.isNotEmpty)
          'ss': {
            for (final e in sub.entries)
              e.key: [e.value.correct, e.value.wrong, if (e.value.total != null) e.value.total],
          },
      };
}

class Settings {
  Settings({
    this.name = '',
    this.field = 'SAY',
    DateTime? examDate,
    this.dailyMinutes = 240,
    this.minMinutes = 120,
    this.maxMinutes = 360,
    this.maxSubjects = 2,
    this.starSeen = '',
    this.planMode = 0,
    this.uiVersion = 0,
    this.planDay = DateTime.saturday,
    this.weekStartV = 0,
    this.examWeekday = DateTime.sunday,
    this.mixEvery = 3,
    this.planDays = 7,
    this.themeMode = 0,
    this.colorScheme = 0,
    this.onboarded = false,
    this.weeklyQuestions = 500,
    this.hasPlotter = true,
    this.goal,
    LifeHabits? life,
    this.lockOn = false,
    this.alarmOn = false,
    Map<int, int>? alarmTimes,
    this.sitAt,
    this.startDate,
    Map<int, double>? grades,
    this.diploma,
    this.obpBroken = false,
    DailyMinCfg? dailyMin,
    this.dailyMinShown,
    this.lessonMin = 40,
    this.clockStyle = 0,
    Map<String, double>? targetNets,
  })  : life = life ?? LifeHabits(),
        alarmTimes = alarmTimes ?? {},
        grades = grades ?? {},
        targetNets = targetNets ?? {},
        dailyMin = dailyMin ?? DailyMinCfg(),
        examDate = examDate ?? DateTime(2028, 6, 17, 10, 15);

  String name;
  String field; // SAY | EA | SÖZ | DİL
  DateTime examDate;

  /// Günlük çalışma hedefi (optimum, dakika).
  int dailyMinutes;

  /// Günlük alt sınır: bunun altı "eksik gün".
  int minMinutes;

  /// Günlük üst sınır: bundan fazlası verimsiz, dinlen.
  int maxMinutes;

  /// Günde en fazla kaç farklı derse çalışılır (1 ya da 2). Fazlası dağıtır.
  int maxSubjects;

  /// 6 yıldız (ölüm) kutlamasının gösterildiği hafta (pazartesi, yyyy-mm-dd).
  String starSeen;

  /// 0: saat hedefi — ne çalışacağını sen seçersin. 1: otomatik plan (ÇAKIR görev dağıtır).
  int planMode;

  /// Tek seferlik düzenlemelerin sürümü.
  int uiVersion;

  /// Haftanın başladığı gün (1 Pzt … 7 Paz): haftalık soru sayacı, dershane çizelgesi,
  /// haftalık hedefler ve ajanda haftası bu günden sayılır. Aynı zamanda planlama günü.
  int planDay;

  /// Hafta başı geçişi yapıldı mı (1: cumartesiye taşındı).
  int weekStartV;
  int examWeekday;
  int mixEvery;
  int planDays;
  int themeMode; // 0 koyu, 1 açık, 2 sistem

  /// Renk teması: 0 Gece, 1 Klasik (amber), 2 Okyanus, 3 Orman, 4 Gül.
  int colorScheme;
  bool onboarded;

  /// Dershanenin haftalık soru hedefi.
  int weeklyQuestions;

  /// Pen plotter (Plotter Studio + GRBL/FluidNC) var: performans/ödev yazıları plotter'la yazılır.
  bool hasPlotter;

  /// Hedef bölüm + sıralama.
  Goal? goal;

  /// Kendi beyan ettiğin günlük ortalamalar (uyku, oyun, yemek...).
  LifeHabits life;

  /// Kilit modu: bugünkü görevler bitmeden diğer uygulamalar (Kısayollar ile) kilitli.
  bool lockOn;

  /// Çalışma alarmı açık mı.
  bool alarmOn;

  /// Gün → alarm saati (gece yarısından dakika). Boşsa rutindeki ilk çalışma bloğu.
  final Map<int, int> alarmTimes;

  /// En son "oturdum" denilen an.
  DateTime? sitAt;

  /// Programın başladığı gün ("Her şeye bugün başla"). Seri ve biriken işler bu günden sayılır.
  DateTime? startDate;

  /// Sınıf yıl sonu ortalamaları (9–12 → 0–100). Diploma notu tahmini buradan.
  final Map<int, double> grades;

  /// Diploma notu (0–100); boşsa [grades]'ten tahmin edilir.
  double? diploma;

  /// Geçen yıl bir programa yerleştin mi? Evet ise OBP katsayısı 0,12 yerine 0,06 (kırık OBP).
  bool obpBroken;

  /// Günün asgarisi (paragraf / geometri / kitap) ve açılışta en son gösterildiği gün.
  DailyMinCfg dailyMin;

  /// Ekran saati modeli: 0 kayan rakam, 1 kart, 2 halka.
  int clockStyle;
  DateTime? dailyMinShown;

  /// Okulda bir ders kaç dakika ("2 ders geometri çözdüm" → 2 × bu).
  int lessonMin;

  /// Simülatörde C senaryosu için kendi hedef netlerin (bölüm anahtarı → net, ör. 'ayt-mat').
  final Map<String, double> targetNets;

  /// Diploma notu: girildiyse o, yoksa sınıf ortalamalarından (eksik yıllar son bilinen ortalamayla).
  /// İkinci değer: tahmin mi.
  (double, bool)? get diplomaEstimate {
    if (diploma != null) return (diploma!, false);
    if (grades.isEmpty) return null;
    final ys = [9, 10, 11, 12];
    double? last;
    var sum = 0.0;
    var guessed = false;
    for (final y in ys) {
      final g = grades[y] ?? last;
      if (g == null) continue;
      if (grades[y] == null) guessed = true;
      last = g;
      sum += g;
    }
    // Baştaki eksik yıllar: ilk bilinenle.
    final first = grades[ys.firstWhere((y) => grades[y] != null)]!;
    for (final y in ys) {
      if (grades[y] != null) break;
      sum += first;
      guessed = true;
    }
    return (sum / 4, guessed);
  }

  /// OBP (250–500) = diploma × 5.
  double? get obp => diplomaEstimate == null ? null : (diplomaEstimate!.$1 * 5).clamp(250, 500).toDouble();

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        name: (j['name'] ?? '') as String,
        field: (j['field'] ?? 'SAY') as String,
        examDate: _date(j['examDate']),
        dailyMinutes: (j['dailyMinutes'] ?? 240) as int,
        minMinutes: (j['mn'] ?? 120) as int,
        maxMinutes: (j['mx'] ?? 360) as int,
        maxSubjects: (j['ms'] ?? 2) as int,
        starSeen: (j['ss'] ?? '') as String,
        planMode: (j['pm'] ?? 0) as int,
        uiVersion: (j['uv'] ?? 0) as int,
        planDay: (j['pd'] ?? DateTime.sunday) as int,
        weekStartV: (j['wsv'] ?? 0) as int,
        examWeekday: (j['examWeekday'] ?? DateTime.sunday) as int,
        mixEvery: (j['mixEvery'] ?? 3) as int,
        planDays: (j['planDays'] ?? 7) as int,
        themeMode: (j['themeMode'] ?? 0) as int,
        colorScheme: (j['cs'] ?? 0) as int,
        onboarded: (j['onboarded'] ?? false) as bool,
        weeklyQuestions: (j['weeklyQuestions'] ?? 500) as int,
        hasPlotter: (j['hasPlotter'] ?? true) as bool,
        goal: j['goal'] == null ? null : Goal.fromJson(j['goal'] as Map<String, dynamic>),
        life: j['life'] == null ? null : LifeHabits.fromJson(j['life'] as Map<String, dynamic>),
        lockOn: (j['lockOn'] ?? false) as bool,
        alarmOn: (j['alarmOn'] ?? false) as bool,
        alarmTimes: {
          for (final e in ((j['alarms'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries)
            int.parse(e.key): e.value as int,
        },
        sitAt: _date(j['sitAt']),
        startDate: _date(j['sd']),
        grades: {
          for (final e in ((j['gr'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries)
            int.parse(e.key): (e.value as num).toDouble(),
        },
        diploma: (j['dp'] as num?)?.toDouble(),
        obpBroken: (j['ob'] ?? false) as bool,
        dailyMin: DailyMinCfg.fromJson(j['dmn'] as Map<String, dynamic>?),
        dailyMinShown: _date(j['dms']),
        lessonMin: (j['lm'] ?? 40) as int,
        clockStyle: (j['clk'] ?? 0) as int,
        targetNets: {
          for (final e in ((j['tn'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble(),
        },
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'field': field,
        'examDate': examDate.toIso8601String(),
        'dailyMinutes': dailyMinutes,
        'mn': minMinutes,
        'mx': maxMinutes,
        'ms': maxSubjects,
        if (starSeen.isNotEmpty) 'ss': starSeen,
        'pm': planMode,
        'uv': uiVersion,
        'pd': planDay,
        if (weekStartV != 0) 'wsv': weekStartV,
        'examWeekday': examWeekday,
        'mixEvery': mixEvery,
        'planDays': planDays,
        'themeMode': themeMode,
        'cs': colorScheme,
        'onboarded': onboarded,
        'weeklyQuestions': weeklyQuestions,
        'hasPlotter': hasPlotter,
        if (goal != null) 'goal': goal!.toJson(),
        'life': life.toJson(),
        'lockOn': lockOn,
        'alarmOn': alarmOn,
        if (alarmTimes.isNotEmpty) 'alarms': {for (final e in alarmTimes.entries) '${e.key}': e.value},
        if (sitAt != null) 'sitAt': sitAt!.toIso8601String(),
        if (startDate != null) 'sd': startDate!.toIso8601String(),
        if (grades.isNotEmpty) 'gr': {for (final e in grades.entries) '${e.key}': e.value},
        if (diploma != null) 'dp': diploma,
        if (obpBroken) 'ob': true,
        'dmn': dailyMin.toJson(),
        if (dailyMinShown != null) 'dms': dailyMinShown!.toIso8601String(),
        if (lessonMin != 40) 'lm': lessonMin,
        if (clockStyle != 0) 'clk': clockStyle,
        if (targetNets.isNotEmpty) 'tn': targetNets,
      };
}

/// Hedef: bölüm/program + hedef başarı sırası.
class Goal {
  Goal({
    required this.program,
    required this.type,
    required this.rank,
    this.university = '',
    this.code,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  String program;
  String university;
  String type; // SAY | EA | SÖZ | DİL
  int rank;
  String? code; // YÖK Atlas program kodu (varsa)
  DateTime createdAt;

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        program: (j['p'] ?? '') as String,
        university: (j['u'] ?? '') as String,
        type: (j['t'] ?? 'SAY') as String,
        rank: (j['r'] ?? 10000) as int,
        code: j['c'] as String?,
        createdAt: _date(j['at']),
      );

  Map<String, dynamic> toJson() => {
        'p': program,
        if (university.isNotEmpty) 'u': university,
        't': type,
        'r': rank,
        if (code != null) 'c': code,
        'at': createdAt.toIso8601String(),
      };
}

/// Günlük ortalamalar (saat). friends: haftalık saat.
class LifeHabits {
  LifeHabits({this.sleep = 0, this.game = 0, this.food = 0, this.phone = 0, this.friends = 0, this.sport = 0, this.updated});

  double sleep, game, food, phone, friends, sport;
  DateTime? updated;

  bool get filled => updated != null;

  factory LifeHabits.fromJson(Map<String, dynamic> j) {
    double d(String k) => ((j[k] ?? 0) as num).toDouble();
    return LifeHabits(
      sleep: d('sl'),
      game: d('gm'),
      food: d('fd'),
      phone: d('ph'),
      friends: d('fr'),
      sport: d('sp'),
      updated: _date(j['at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'sl': sleep,
        'gm': game,
        'fd': food,
        'ph': phone,
        'fr': friends,
        'sp': sport,
        if (updated != null) 'at': updated!.toIso8601String(),
      };
}

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v as String);

// ---------------------------------------------------------------------------
// Okul sınavları ve notlar
// ---------------------------------------------------------------------------

class SchoolCourse {
  const SchoolCourse(this.name, this.hours, [this.subjectId]);
  final String name;

  /// Haftalık ders saati (ağırlıklı ortalama için).
  final int hours;

  /// Konu ağacındaki karşılığı (sınav konularını seçmek için).
  final String? subjectId;
}

/// 11. sınıf için varsayılan dersler. Saatler okula ve seçmeli derslere göre değişebilir.
const defaultCourses = [
  SchoolCourse('Türk Dili ve Edebiyatı', 5, 'ayt-edb'),
  SchoolCourse('Matematik', 6, 'ayt-mat'),
  SchoolCourse('Fizik', 4, 'ayt-fiz'),
  SchoolCourse('Kimya', 4, 'ayt-kim'),
  SchoolCourse('Biyoloji', 4, 'ayt-biy'),
  SchoolCourse('Tarih', 2, 'ayt-tar'),
  SchoolCourse('Coğrafya', 2, 'ayt-cog'),
  SchoolCourse('Felsefe', 2, 'ayt-fel'),
  SchoolCourse('Din Kültürü ve Ahlak Bilgisi', 2, 'tyt-din'),
  SchoolCourse('Yabancı Dil', 4),
  SchoolCourse('Beden Eğitimi ve Spor', 2),
  SchoolCourse('Sanat Eğitimi', 1),
  SchoolCourse('Girişimcilik', 1),
];

const schoolExamKinds = ['Yazılı', 'Performans', 'Sözlü', 'Uygulama', 'Proje'];

/// Okul sınavında bir öğrenme çıktısının (kazanımın) puanı — OYS raporundan.
class Outcome {
  Outcome(this.name, this.max, this.got, [this.topicId]);
  final String name;
  final double max;
  final double got;
  String? topicId;

  double get ratio => max <= 0 ? 0 : got / max;

  factory Outcome.fromJson(List j) =>
      Outcome(j[0] as String, (j[1] as num).toDouble(), (j[2] as num).toDouble(), j.length > 3 ? j[3] as String? : null);

  List toJson() => [name, max, got, if (topicId != null) topicId];
}

class SchoolExam {
  SchoolExam({
    required this.id,
    required this.course,
    required this.term,
    required this.kind,
    required this.no,
    required this.date,
    this.score,
    this.topicIds = const [],
    this.note = '',
    this.outcomes = const [],
  });

  final String id;
  String course;

  /// Kazanım bazlı puanlar (OYS raporu).
  List<Outcome> outcomes;

  /// 1. ya da 2. dönem.
  int term;
  String kind;
  int no;
  DateTime date;

  /// Not (0-100). Sınav henüz olmadıysa null.
  double? score;
  List<String> topicIds;
  String note;

  bool get pending => score == null;
  String get label => '$kind $no';

  factory SchoolExam.fromJson(Map<String, dynamic> j) => SchoolExam(
        id: j['id'] as String,
        course: j['c'] as String,
        term: (j['t'] ?? 1) as int,
        kind: (j['k'] ?? 'Yazılı') as String,
        no: (j['no'] ?? 1) as int,
        date: DateTime.parse(j['d'] as String),
        score: (j['s'] as num?)?.toDouble(),
        topicIds: [for (final t in (j['tp'] ?? const [])) t as String],
        note: (j['n'] ?? '') as String,
        outcomes: [for (final o in (j['oc'] ?? const [])) Outcome.fromJson(o as List)],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'c': course,
        't': term,
        'k': kind,
        'no': no,
        'd': date.toIso8601String(),
        if (score != null) 's': score,
        if (topicIds.isNotEmpty) 'tp': topicIds,
        if (note.isNotEmpty) 'n': note,
        if (outcomes.isNotEmpty) 'oc': [for (final o in outcomes) o.toJson()],
      };
}

// ---------------------------------------------------------------------------
// Haftalık program (okul, dershane, kütüphane) ve dershane ödevleri
// ---------------------------------------------------------------------------

enum BlockKind { school, commute, dershane, library, home, coach, other }

const blockLabels = {
  BlockKind.school: 'Okul',
  BlockKind.commute: 'Yol',
  BlockKind.dershane: 'Dershane dersi',
  BlockKind.library: 'Kütüphane (çalışma)',
  BlockKind.home: 'Evde çalışma',
  BlockKind.coach: 'Koçluk görüşmesi',
  BlockKind.other: 'Diğer',
};

/// Bu bloklarda kendi çalışmanı yaparsın; plan bu sürelere göre kurulur.
bool isStudyBlock(BlockKind k) => k == BlockKind.library || k == BlockKind.home;

class RoutineBlock {
  RoutineBlock({required this.weekday, required this.start, required this.end, required this.kind, this.title = '', this.alarm = false});

  int weekday; // DateTime.monday … DateTime.sunday
  int start; // gece yarısından beri dakika
  int end;
  BlockKind kind;
  String title;

  /// Blok başlarken alarm çalsın mı.
  bool alarm;

  int get length => (end - start).clamp(0, 24 * 60);
  String get name => title.isEmpty ? blockLabels[kind]! : title;

  factory RoutineBlock.fromJson(Map<String, dynamic> j) => RoutineBlock(
        weekday: j['w'] as int,
        start: j['s'] as int,
        end: j['e'] as int,
        kind: BlockKind.values[(j['k'] ?? 0) as int],
        title: (j['t'] ?? '') as String,
        alarm: (j['al'] ?? false) as bool,
      );

  Map<String, dynamic> toJson() => {'w': weekday, 's': start, 'e': end, 'k': kind.index, if (title.isNotEmpty) 't': title, if (alarm) 'al': true};

  RoutineBlock copy() => RoutineBlock(weekday: weekday, start: start, end: end, kind: kind, title: title, alarm: alarm);
}

int hm(int h, int m) => h * 60 + m;
String fmtHm(int v) => '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toString().padLeft(2, '0')}';

/// Başlangıç programı: okul 08:30–15:45, çarşamba ve hafta sonu dershane,
/// okul çıkışı ve hafta sonu dershane kütüphanesi.
List<RoutineBlock> defaultRoutine() {
  RoutineBlock b(int w, int s, int e, BlockKind k, [String t = '']) =>
      RoutineBlock(weekday: w, start: s, end: e, kind: k, title: t);
  return [
    for (final w in [1, 2, 3, 4, 5]) ...[
      b(w, hm(8, 0), hm(8, 30), BlockKind.commute, 'Evden çık (babam varsa 08:20)'),
      b(w, hm(8, 30), hm(15, 45), BlockKind.school),
    ],
    for (final w in [1, 2, 4, 5]) ...[
      b(w, hm(15, 45), hm(16, 20), BlockKind.commute, 'Dershaneye geç, bir şey ye'),
      b(w, hm(16, 20), hm(20, 0), BlockKind.library, 'Dershane kütüphanesi'),
      b(w, hm(20, 0), hm(20, 45), BlockKind.commute, 'Eve dönüş'),
    ],
    b(3, hm(15, 45), hm(16, 30), BlockKind.commute, 'Dershaneye geç'),
    b(3, hm(16, 30), hm(19, 30), BlockKind.dershane),
    b(3, hm(19, 30), hm(21, 0), BlockKind.library, 'Dershane kütüphanesi'),
    b(6, hm(10, 0), hm(13, 0), BlockKind.home, 'Evde: ödev + soru'),
    b(6, hm(14, 15), hm(14, 50), BlockKind.commute, 'Dershaneye yol'),
    b(6, hm(14, 50), hm(18, 50), BlockKind.dershane),
    b(6, hm(19, 10), hm(21, 30), BlockKind.library, 'Dershane kütüphanesi'),
    b(7, hm(8, 25), hm(9, 0), BlockKind.commute, 'Dershaneye yol'),
    b(7, hm(9, 0), hm(13, 5), BlockKind.dershane),
    b(7, hm(13, 10), hm(14, 10), BlockKind.coach),
    b(7, hm(14, 15), hm(21, 30), BlockKind.library, 'Dershane kütüphanesi'),
  ];
}

/// Dershane / koç ödevi.
class Homework {
  Homework({
    required this.id,
    required this.title,
    required this.due,
    this.subjectId,
    this.questions = 0,
    this.done = false,
    this.note = '',
  });

  final String id;
  String title;
  DateTime due;
  String? subjectId;
  int questions;
  bool done;
  String note;

  factory Homework.fromJson(Map<String, dynamic> j) => Homework(
        id: j['id'] as String,
        title: j['t'] as String,
        due: DateTime.parse(j['d'] as String),
        subjectId: j['sb'] as String?,
        questions: (j['q'] ?? 0) as int,
        done: (j['dn'] ?? false) as bool,
        note: (j['n'] ?? '') as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        't': title,
        'd': due.toIso8601String(),
        if (subjectId != null) 'sb': subjectId,
        if (questions > 0) 'q': questions,
        if (done) 'dn': true,
        if (note.isNotEmpty) 'n': note,
      };

  /// Tahmini süre: soru başı 1,5 dk, en az 20 dk.
  int get minutes => questions > 0 ? (questions * 1.5).round().clamp(20, 600) : 30;
}

/// Konunun YouTube'da anlatım araması (sabitlenmiş video yoksa).
String youtubeSearchUrl(Topic t) {
  final exam = t.subject.id.startsWith('tyt') ? 'TYT' : 'AYT';
  return 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('$exam ${t.subject.name} ${t.name} konu anlatımı')}';
}
