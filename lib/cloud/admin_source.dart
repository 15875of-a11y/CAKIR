import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../util.dart';
import 'admin_data.dart';
import 'app_usage.dart';

/// Admin panelinin veri kaynağı: gerçek (Supabase) ya da önizleme (örnek veri).
abstract class AdminSource {
  bool get demo;
  Future<AdminSnapshot> load({int days = 14});
  Future<void> sendCommands(List<CloudCommand> commands);
  Future<void> setCommandActive(int id, bool active);
  Future<void> deleteCommand(int id);
  Future<void> setRole(String userId, String role);
  Future<void> setDisabled(String userId, bool disabled);
  Future<void> setNote(String userId, String note);
  Future<void> rename(String userId, String name);
  /// Otomatik takip (Kısayollar) kayıtları.
  Future<List<AppEvent>> appEvents(String userId, {int days = 14});
}

class SupabaseAdminSource implements AdminSource {
  SupabaseAdminSource(this.db);
  final SupabaseClient db;

  @override
  bool get demo => false;

  @override
  Future<AdminSnapshot> load({int days = 14}) async {
    final since = addDays(today(), -days).toUtc().toIso8601String();
    final res = await Future.wait([
      db.from('profiles').select().order('last_seen', ascending: false, nullsFirst: false),
      db.from('app_sessions').select().gte('last_ping', since).order('started_at', ascending: false).limit(5000),
      db.from('activity').select().gte('at', since).order('at', ascending: false).limit(5000),
      db.from('commands').select().order('created_at', ascending: false).limit(500),
      db.from('command_receipts').select().limit(10000),
    ]);
    return AdminSnapshot(
      profiles: [for (final j in res[0]) CloudProfile.fromJson(j)],
      sessions: [for (final j in res[1]) CloudSession.fromJson(j)],
      activity: [for (final j in res[2]) CloudActivity.fromJson(j)],
      commands: [for (final j in res[3]) CloudCommand.fromJson(j)],
      receipts: [for (final j in res[4]) CloudReceipt.fromJson(j)],
    );
  }

  @override
  Future<void> sendCommands(List<CloudCommand> commands) =>
      db.from('commands').insert([for (final c in commands) c.toInsert()]);

  @override
  Future<void> setCommandActive(int id, bool active) => db.from('commands').update({'active': active}).eq('id', id);

  @override
  Future<void> deleteCommand(int id) => db.from('commands').delete().eq('id', id);

  @override
  Future<void> setRole(String userId, String role) => db.from('profiles').update({'role': role}).eq('id', userId);

  @override
  Future<void> setDisabled(String userId, bool disabled) => db.from('profiles').update({'disabled': disabled}).eq('id', userId);

  @override
  Future<void> setNote(String userId, String note) => db.from('profiles').update({'admin_note': note}).eq('id', userId);

  @override
  Future<void> rename(String userId, String name) => db.from('profiles').update({'name': name}).eq('id', userId);

  @override
  Future<List<AppEvent>> appEvents(String userId, {int days = 14}) async {
    try {
      final since = addDays(today(), -days).toUtc().toIso8601String();
      final rows = await db.from('app_events').select().eq('user_id', userId).gte('at', since).order('at').limit(5000);
      return [for (final j in rows) AppEvent.fromJson(j)];
    } catch (_) {
      return const []; // tablo henüz kurulmamış olabilir
    }
  }
}

/// Bulut kurulmadan paneli görmek için örnek veri. Değişiklikler sadece bellekte.
class DemoAdminSource implements AdminSource {
  DemoAdminSource() : _snap = _build();
  AdminSnapshot _snap;
  int _nextId = 1000;

  @override
  bool get demo => true;

  @override
  Future<AdminSnapshot> load({int days = 14}) async {
    _snap = AdminSnapshot(
      profiles: _snap.profiles,
      sessions: _snap.sessions,
      activity: _snap.activity,
      commands: _snap.commands,
      receipts: _snap.receipts,
    );
    return _snap;
  }

  @override
  Future<void> sendCommands(List<CloudCommand> commands) async {
    for (final c in commands) {
      _snap.commands.insert(
        0,
        CloudCommand(
          id: _nextId++,
          target: c.target,
          kind: c.kind,
          title: c.title,
          body: c.body,
          minutes: c.minutes,
          questions: c.questions,
          subject: c.subject,
          due: c.due,
          important: c.important,
        ),
      );
    }
  }

  @override
  Future<void> setCommandActive(int id, bool active) async {
    for (final c in _snap.commands) {
      if (c.id == id) c.active = active;
    }
  }

  @override
  Future<void> deleteCommand(int id) async => _snap.commands.removeWhere((c) => c.id == id);

  @override
  Future<void> setRole(String userId, String role) async => _snap.profile(userId)?.role = role;

  @override
  Future<void> setDisabled(String userId, bool disabled) async => _snap.profile(userId)?.disabled = disabled;

  @override
  Future<void> setNote(String userId, String note) async => _snap.profile(userId)?.adminNote = note;

  @override
  Future<void> rename(String userId, String name) async => _snap.profile(userId)?.name = name;

  @override
  Future<List<AppEvent>> appEvents(String userId, {int days = 14}) async {
    final r = Random(userId.hashCode);
    final out = <AppEvent>[];
    final d0 = today();
    for (var i = days - 1; i >= 0; i--) {
      final d = addDays(d0, -i);
      var t = d.add(Duration(hours: 16 + r.nextInt(3), minutes: r.nextInt(50)));
      for (var k = r.nextInt(4); k > 0; k--) {
        final end = t.add(Duration(minutes: 20 + r.nextInt(70)));
        if (end.isAfter(DateTime.now())) break;
        out..add(AppEvent(app: trackedApp, open: true, at: t))..add(AppEvent(app: trackedApp, open: false, at: end));
        t = end.add(Duration(minutes: 5 + r.nextInt(40)));
      }
    }
    return out;
  }

  static AdminSnapshot _build() {
    final r = Random(7);
    final now = DateTime.now();
    final names = ['Sen (admin)', 'Ali Yılmaz', 'Zeynep Kaya', 'Mert Demir', 'Elif Şahin', 'Can Öztürk', 'Deniz Arslan'];
    final profiles = <CloudProfile>[];
    final sessions = <CloudSession>[];
    final activity = <CloudActivity>[];
    var sid = 1, aid = 1;
    for (var i = 0; i < names.length; i++) {
      final id = 'demo-$i';
      final lazy = i == 5; // biri 3 gündür girmemiş
      final lastSeen = i <= 2
          ? now.subtract(Duration(seconds: 30 + i * 20))
          : now.subtract(Duration(hours: lazy ? 75 : 2 + i * 3));
      final wq = lazy ? 60 : 180 + r.nextInt(300);
      profiles.add(CloudProfile(
        id: id,
        email: 'ornek$i@mail.com',
        name: names[i],
        role: i == 0 ? 'admin' : 'user',
        disabled: i == 6,
        createdAt: now.subtract(Duration(days: 20 + i)),
        lastSeen: lastSeen,
        stats: {'wq': wq, 'wt': 500, 'wm': lazy ? 90 : 300 + r.nextInt(600), 'dm': r.nextInt(150), 'tt': 3, 'td': r.nextInt(4), 'tp': 20 + r.nextInt(60), 'tpa': 264, 'dl': 555, 'ln': 55 + r.nextInt(40) + 0.25, 'lk': 'TYT'},
        statsAt: now.subtract(const Duration(minutes: 10)),
      ));
      if (i <= 2) {
        // Şu an açık oturum.
        final st = now.subtract(Duration(minutes: 18 + i * 17));
        sessions.add(CloudSession(id: sid++, userId: id, startedAt: st, lastPing: lastSeen, activeSec: lastSeen.difference(st).inSeconds, platform: 'web • iPhone/iPad'));
      }
      for (var d = 13; d >= 0; d--) {
        if (lazy && d < 3) continue;
        final day = addDays(dayOf(now), -d);
        final n = r.nextInt(3) + (d == 0 && i <= 2 ? 1 : 0);
        for (var k = 0; k < n; k++) {
          final start = day.add(Duration(hours: 16 + k * 2, minutes: r.nextInt(50)));
          if (start.isAfter(now.subtract(const Duration(hours: 2)))) continue;
          var end = start.add(Duration(minutes: 15 + r.nextInt(80)));
          if (end.isAfter(now)) end = now;
          sessions.add(CloudSession(id: sid++, userId: id, startedAt: start, lastPing: end, activeSec: end.difference(start).inSeconds, platform: k.isEven ? 'web • iPhone' : 'android'));
          final q = 10 + r.nextInt(40);
          final c = (q * (0.55 + r.nextDouble() * 0.35)).round();
          final subjects = ['tyt-mat', 'tyt-tur', 'ayt-fiz', 'ayt-kim', 'ayt-mat'];
          final sub = subjects[r.nextInt(subjects.length)];
          activity.add(CloudActivity(
            id: aid++,
            userId: id,
            at: end.subtract(const Duration(minutes: 2)),
            kind: k.isEven ? 'task_done' : 'questions',
            title: k.isEven ? 'Konu çalışması' : 'Soru kaydı',
            minutes: k.isEven ? 40 + r.nextInt(30) : 0,
            questions: q,
            correct: c,
            wrong: q - c,
            subject: sub,
          ));
        }
      }
    }
    activity.add(CloudActivity(id: aid++, userId: 'demo-2', at: now.subtract(const Duration(hours: 5)), kind: 'exam', title: 'TYT • Özdebir 3', questions: 108, correct: 82, wrong: 26, meta: {'net': 75.5}));
    sessions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    activity.sort((a, b) => b.at.compareTo(a.at));
    final commands = [
      CloudCommand(id: 3, createdAt: now.subtract(const Duration(hours: 3)), kind: 'task', title: 'Paragraf: 40 soru', body: 'Süre tutarak çöz, yanlışların nedenini yaz.', minutes: 50, questions: 40, subject: 'tyt-tur', due: dayOf(now), important: true),
      CloudCommand(id: 2, createdAt: now.subtract(const Duration(days: 1)), target: 'demo-1', kind: 'homework', title: 'Türev fasikülü 1-3. test', questions: 60, subject: 'ayt-mat', due: addDays(dayOf(now), 2)),
      CloudCommand(id: 1, createdAt: now.subtract(const Duration(days: 2)), kind: 'message', title: 'Cumartesi deneme var', body: 'Cumartesi 09:30 TYT denemesi, 09:15 dershanede ol.'),
    ];
    final receipts = [
      CloudReceipt(commandId: 3, userId: 'demo-1', status: 'done', seenAt: now.subtract(const Duration(hours: 2)), doneAt: now.subtract(const Duration(minutes: 40)), minutes: 55, questions: 40),
      CloudReceipt(commandId: 3, userId: 'demo-2', seenAt: now.subtract(const Duration(hours: 1))),
      CloudReceipt(commandId: 3, userId: 'demo-3', seenAt: now.subtract(const Duration(minutes: 30))),
      CloudReceipt(commandId: 2, userId: 'demo-1', seenAt: now.subtract(const Duration(hours: 20))),
      for (final u in ['demo-1', 'demo-2', 'demo-3', 'demo-4']) CloudReceipt(commandId: 1, userId: u, status: 'done', seenAt: now.subtract(const Duration(days: 1))),
    ];
    return AdminSnapshot(profiles: profiles, sessions: sessions, activity: activity, commands: commands, receipts: receipts);
  }
}
