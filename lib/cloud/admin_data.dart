import '../lock.dart';
import '../models.dart';
import '../routine.dart';
import '../state.dart';
import '../util.dart';

/// Buluttaki kayıtlar ve admin panelinin hesapları (ağdan bağımsız, test edilebilir).

DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();
int _int(Object? v) => v == null ? 0 : (v as num).toInt();

class CloudProfile {
  CloudProfile({
    required this.id,
    this.email = '',
    this.name = '',
    this.role = 'user',
    this.disabled = false,
    this.adminNote = '',
    DateTime? createdAt,
    this.lastSeen,
    this.stats = const {},
    this.statsAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String email;
  String name;
  String role;
  bool disabled;
  String adminNote;
  final DateTime createdAt;
  DateTime? lastSeen;
  Map<String, dynamic> stats;
  DateTime? statsAt;

  bool get isAdmin => role == 'admin';
  String get displayName => name.trim().isNotEmpty ? name.trim() : (email.isNotEmpty ? email.split('@').first : 'İsimsiz');
  String get initial => displayName.characters1.toUpperCase();
  bool onlineAt(DateTime now) => lastSeen != null && now.difference(lastSeen!).inSeconds <= 150;

  int stat(String k) => _int(stats[k]);
  double? statD(String k) => (stats[k] as num?)?.toDouble();

  factory CloudProfile.fromJson(Map<String, dynamic> j) => CloudProfile(
        id: j['id'] as String,
        email: (j['email'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        role: (j['role'] ?? 'user') as String,
        disabled: (j['disabled'] ?? false) as bool,
        adminNote: (j['admin_note'] ?? '') as String,
        createdAt: _dt(j['created_at']),
        lastSeen: _dt(j['last_seen']),
        stats: ((j['stats'] ?? const {}) as Map).cast<String, dynamic>(),
        statsAt: _dt(j['stats_at']),
      );
}

extension on String {
  String get characters1 => isEmpty ? '?' : String.fromCharCode(runes.first);
}

class CloudSession {
  CloudSession({required this.id, required this.userId, required this.startedAt, required this.lastPing, this.activeSec = 0, this.platform = ''});
  final int id;
  final String userId;
  final DateTime startedAt;
  DateTime lastPing;
  int activeSec;
  final String platform;

  /// Oturum süresi (saniye): açılıştan son nabza kadar, en az 1 dakika.
  int get seconds => lastPing.difference(startedAt).inSeconds.clamp(60, 1 << 30);

  factory CloudSession.fromJson(Map<String, dynamic> j) => CloudSession(
        id: _int(j['id']),
        userId: j['user_id'] as String,
        startedAt: _dt(j['started_at'])!,
        lastPing: _dt(j['last_ping'])!,
        activeSec: _int(j['active_sec']),
        platform: (j['platform'] ?? '') as String,
      );
}

class CloudActivity {
  CloudActivity({
    required this.id,
    required this.userId,
    required this.at,
    required this.kind,
    this.title = '',
    this.minutes = 0,
    this.questions = 0,
    this.correct = 0,
    this.wrong = 0,
    this.subject,
    this.meta = const {},
  });
  final int id;
  final String userId;
  final DateTime at;
  final String kind;
  final String title;
  final int minutes, questions, correct, wrong;
  final String? subject;
  final Map<String, dynamic> meta;

  factory CloudActivity.fromJson(Map<String, dynamic> j) => CloudActivity(
        id: _int(j['id']),
        userId: j['user_id'] as String,
        at: _dt(j['at'])!,
        kind: j['kind'] as String,
        title: (j['title'] ?? '') as String,
        minutes: _int(j['minutes']),
        questions: _int(j['questions']),
        correct: _int(j['correct']),
        wrong: _int(j['wrong']),
        subject: j['subject'] as String?,
        meta: ((j['meta'] ?? const {}) as Map).cast<String, dynamic>(),
      );
}

const commandKinds = ['message', 'task', 'homework', 'goal'];
const commandKindLabels = {'message': 'Mesaj', 'task': 'Görev', 'homework': 'Ödev', 'goal': 'Soru hedefi'};

class CloudCommand {
  CloudCommand({
    this.id = 0,
    DateTime? createdAt,
    this.target,
    required this.kind,
    this.title = '',
    this.body = '',
    this.minutes = 0,
    this.questions = 0,
    this.subject,
    this.due,
    this.important = false,
    this.active = true,
  }) : createdAt = createdAt ?? DateTime.now();

  final int id;
  final DateTime createdAt;

  /// null: herkese.
  final String? target;
  final String kind;
  final String title;
  final String body;
  final int minutes, questions;
  final String? subject;
  final DateTime? due;
  final bool important;
  bool active;

  factory CloudCommand.fromJson(Map<String, dynamic> j) => CloudCommand(
        id: _int(j['id']),
        createdAt: _dt(j['created_at']),
        target: j['target'] as String?,
        kind: j['kind'] as String,
        title: (j['title'] ?? '') as String,
        body: (j['body'] ?? '') as String,
        minutes: _int(j['minutes']),
        questions: _int(j['questions']),
        subject: j['subject'] as String?,
        due: j['due'] == null ? null : DateTime.parse(j['due'] as String),
        important: (j['important'] ?? false) as bool,
        active: (j['active'] ?? true) as bool,
      );

  Map<String, dynamic> toInsert() => {
        'target': target,
        'kind': kind,
        'title': title,
        'body': body,
        'minutes': minutes,
        'questions': questions,
        'subject': subject,
        'due': due == null ? null : '${due!.year.toString().padLeft(4, '0')}-${due!.month.toString().padLeft(2, '0')}-${due!.day.toString().padLeft(2, '0')}',
        'important': important,
      };
}

class CloudReceipt {
  CloudReceipt({required this.commandId, required this.userId, this.status = 'seen', DateTime? seenAt, this.doneAt, this.minutes = 0, this.questions = 0, this.reply = ''})
      : seenAt = seenAt ?? DateTime.now();
  final int commandId;
  final String userId;
  String status;
  final DateTime seenAt;
  DateTime? doneAt;
  int minutes, questions;
  String reply;
  bool get done => status == 'done';

  factory CloudReceipt.fromJson(Map<String, dynamic> j) => CloudReceipt(
        commandId: _int(j['command_id']),
        userId: j['user_id'] as String,
        status: (j['status'] ?? 'seen') as String,
        seenAt: _dt(j['seen_at']),
        doneAt: _dt(j['done_at']),
        minutes: _int(j['minutes']),
        questions: _int(j['questions']),
        reply: (j['reply'] ?? '') as String,
      );
}

// ---------------------------------------------------------------------------
// Admin verisi ve hesaplar
// ---------------------------------------------------------------------------

class AdminSnapshot {
  AdminSnapshot({
    required this.profiles,
    required this.sessions,
    required this.activity,
    required this.commands,
    required this.receipts,
    DateTime? now,
  }) : now = now ?? DateTime.now();

  final List<CloudProfile> profiles;
  final List<CloudSession> sessions;
  final List<CloudActivity> activity;
  final List<CloudCommand> commands;
  final List<CloudReceipt> receipts;
  final DateTime now;

  CloudProfile? profile(String id) {
    for (final p in profiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  String nameOf(String? id) => id == null ? 'Herkes' : (profile(id)?.displayName ?? 'Silinmiş kullanıcı');

  List<CloudSession> sessionsOf(String userId) => [for (final s in sessions) if (s.userId == userId) s];
  List<CloudActivity> activityOf(String userId) => [for (final a in activity) if (a.userId == userId) a];

  /// Komutun hedeflediği kullanıcılar (admin hariç, herkese ise tüm kullanıcılar).
  List<CloudProfile> targetsOf(CloudCommand c) =>
      c.target == null ? [for (final p in profiles) if (!p.isAdmin && !p.disabled) p] : [if (profile(c.target!) != null) profile(c.target!)!];

  CloudReceipt? receipt(int commandId, String userId) {
    for (final r in receipts) {
      if (r.commandId == commandId && r.userId == userId) return r;
    }
    return null;
  }

  ({int targets, int seen, int done}) progressOf(CloudCommand c) {
    final t = targetsOf(c);
    var seen = 0, done = 0;
    for (final p in t) {
      final r = receipt(c.id, p.id);
      if (r != null) seen++;
      if (r?.done == true) done++;
    }
    return (targets: t.length, seen: seen, done: done);
  }

  List<CloudCommand> commandsFor(String userId) => [for (final c in commands) if (c.target == null || c.target == userId) c];
}

/// Bir günde uygulamada geçen saniye (oturumların o güne düşen kısmı).
int appSecondsOn(Iterable<CloudSession> sessions, DateTime day) {
  final a = dayOf(day), b = addDays(a, 1);
  var sec = 0;
  for (final s in sessions) {
    final end = s.startedAt.add(Duration(seconds: s.seconds));
    final from = s.startedAt.isAfter(a) ? s.startedAt : a;
    final to = end.isBefore(b) ? end : b;
    if (to.isAfter(from)) sec += to.difference(from).inSeconds;
  }
  return sec;
}

/// Son [days] günün uygulama süresi (dakika), eskiden yeniye.
List<int> dailyAppMinutes(Iterable<CloudSession> sessions, DateTime now, {int days = 7}) => [
      for (var i = days - 1; i >= 0; i--) appSecondsOn(sessions, addDays(dayOf(now), -i)) ~/ 60,
    ];

class UserSummary {
  UserSummary({
    required this.profile,
    required this.online,
    required this.todayMin,
    required this.weekMin,
    required this.loginsToday,
    required this.loginsWeek,
    required this.weekQuestions,
    required this.weekTarget,
    required this.weekStudyMin,
    required this.lastActivity,
    required this.openCommands,
  });
  final CloudProfile profile;
  final bool online;
  final int todayMin, weekMin, loginsToday, loginsWeek;
  final int weekQuestions, weekTarget, weekStudyMin;
  final DateTime? lastActivity;

  /// Yapılmamış görev/ödev komutu sayısı.
  final int openCommands;

  /// Haftalık soru hedefinin beklenen ilerlemesine göre geride mi?
  bool behindOn(DateTime now) {
    if (weekTarget <= 0) return false;
    final day = now.weekday; // 1..7
    return weekQuestions < weekTarget * (day - 1) / 7 * 0.8;
  }

  /// Son görülme 2 günden eski mi?
  bool inactive(DateTime now) => profile.lastSeen == null || now.difference(profile.lastSeen!).inHours >= 48;
}

UserSummary summarize(AdminSnapshot snap, CloudProfile p) {
  final now = snap.now;
  final sessions = snap.sessionsOf(p.id);
  final weekStart = weekStartOf(now);
  var weekSec = 0;
  for (var d = weekStart; !d.isAfter(dayOf(now)); d = addDays(d, 1)) {
    weekSec += appSecondsOn(sessions, d);
  }
  final acts = snap.activityOf(p.id);
  var wq = 0;
  DateTime? last;
  for (final a in acts) {
    if (!a.at.isBefore(weekStart)) wq += a.questions;
    if (last == null || a.at.isAfter(last)) last = a.at;
  }
  var open = 0;
  for (final c in snap.commandsFor(p.id)) {
    if (!c.active || c.kind == 'message' || c.kind == 'goal') continue;
    if (c.target == null && p.isAdmin) continue;
    if (snap.receipt(c.id, p.id)?.done != true) open++;
  }
  // Uygulamanın gönderdiği özet daha doğru (çevrimdışı girilenler dahil); yoksa etkinlikten hesapla.
  final statsFresh = p.statsAt != null && !p.statsAt!.isBefore(weekStart);
  return UserSummary(
    profile: p,
    online: p.onlineAt(now),
    todayMin: appSecondsOn(sessions, now) ~/ 60,
    weekMin: weekSec ~/ 60,
    loginsToday: sessions.where((s) => sameDay(s.startedAt, now)).length,
    loginsWeek: sessions.where((s) => !s.startedAt.isBefore(weekStart)).length,
    weekQuestions: statsFresh ? p.stat('wq') : wq,
    weekTarget: p.stat('wt') > 0 ? p.stat('wt') : 500,
    weekStudyMin: statsFresh ? p.stat('wm') : acts.where((a) => !a.at.isBefore(weekStart)).fold(0, (s, a) => s + a.minutes),
    lastActivity: last,
    openCommands: open,
  );
}

String fmtAgo(DateTime? t, DateTime now) {
  if (t == null) return 'hiç';
  final d = now.difference(t);
  if (d.inSeconds < 150) return 'şu an';
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  if (d.inHours < 24) return '${d.inHours} sa önce';
  if (d.inDays < 7) return '${d.inDays} gün önce';
  return fmtDateShort(t);
}

String fmtClockHm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------------------
// Uygulamanın buluta gönderdiği özet
// ---------------------------------------------------------------------------

/// Profil özeti: admin panelindeki sayılar. Kısa anahtarlar (jsonb).
Map<String, dynamic> buildStats(AppState s) {
  final now = DateTime.now();
  final t0 = today();
  final w = weekQuestions(s);
  final weekStart = weekStartOf(t0);
  var wm = 0, dm = 0;
  for (final l in s.logs) {
    if (!l.date.isBefore(weekStart)) wm += l.minutes;
    if (sameDay(l.date, now)) dm += l.minutes;
  }
  final todays = s.tasksOn(t0);
  final last = s.mockExams.isEmpty ? null : s.mockExams.last;
  final gate = gateOf(s);
  var doneTopics = 0;
  for (final p in s.progress.values) {
    if (p.status == TopicStatus.done) doneTopics++;
  }
  return {
    'wq': w.total,
    'wt': w.target,
    'wm': wm,
    'dm': dm,
    'tt': todays.length,
    'td': todays.where((t) => t.done).length,
    'tp': doneTopics,
    'tpa': s.curriculum.topicById.length,
    'hw': s.homework.where((h) => !h.done).length,
    'dl': daysBetween(t0, s.settings.examDate),
    'fd': s.settings.field,
    if (last != null) 'ln': double.parse(last.net.toStringAsFixed(2)),
    if (last != null) 'lk': last.kind,
    if (last != null) 'ld': last.date.toIso8601String().substring(0, 10),
    // Kilit ve alarm (Kısayollar okur)
    'gd': t0.toIso8601String().substring(0, 10),
    'gl': s.settings.lockOn,
    'gx': gate.left,
    'gm': gate.minutesLeft,
    'am': s.settings.alarmOn ? (alarmMinuteFor(s, now) ?? -1) : -1,
    'so': satToday(s),
    'als': [for (final a in alarmsFor(s, now)) a.minute],
    'alw': weekAlarms(s, from: now),
    'sm': s.settings.sitAt != null && sameDay(s.settings.sitAt!, now) ? s.settings.sitAt!.hour * 60 + s.settings.sitAt!.minute : -1,
  };
}
