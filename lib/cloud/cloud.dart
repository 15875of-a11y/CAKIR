import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../state.dart';
import '../util.dart';
import 'admin_data.dart';
import '../sync_merge.dart';
import 'admin_source.dart';
import 'app_usage.dart';

/// Supabase proje bilgileri. Derlerken verilebilir:
///   flutter build web --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// ya da uygulamada Ayarlar → Bulut bağlantısı'ndan girilir.
/// Anon (public) anahtar uygulamada durabilir; güvenliği veritabanı kuralları (RLS) sağlar.
const _defaultUrl = String.fromEnvironment('SUPABASE_URL');
const _defaultKey = String.fromEnvironment('SUPABASE_ANON_KEY');

/// Tek bulut bağlantısı (uygulama boyunca).
final cloud = Cloud();

class Cloud extends ChangeNotifier {
  static const _cfgKey = 'cakir_cloud_cfg';
  static const _appliedKey = 'cakir_cloud_applied';

  String url = _defaultUrl;
  String anonKey = _defaultKey;
  bool get configured => url.isNotEmpty && anonKey.isNotEmpty;

  bool initialized = false;
  String? initError;
  SupabaseClient? get db => initialized ? Supabase.instance.client : null;
  User? get user => db?.auth.currentUser;
  bool get signedIn => user != null;

  CloudProfile? me;
  bool get isAdmin => me?.isAdmin == true && me?.disabled != true;
  bool get blocked => me?.disabled == true;

  /// Yöneticiden gelen, henüz kapatılmamış mesajlar.
  final List<CloudCommand> inbox = [];

  AppState? _state;
  SharedPreferences? _prefs;
  final Set<int> _applied = {};
  int? _sessionId;
  DateTime? _lastPing;
  Timer? _timer;
  AppLifecycleListener? _life;
  bool _visible = true;
  bool _statsDirty = true, _backupDirty = false;
  Timer? _statsDebounce;

  // Cihazlar arası eşitleme
  static const _syncAtKey = 'cakir_sync_at', _localAtKey = 'cakir_local_at';
  DateTime? _syncedAt; // buluttaki hangi sürümle aynıyız (sunucu saati)
  DateTime? _localAt; // bu cihazda son değişiklik
  bool _applyingRemote = false;
  Timer? _syncDebounce;

  /// Yeni cihazda ilk eşitleme bitti mi (bitmeden kurulum ekranı gösterilmez).
  bool firstSyncDone = false;
  DateTime? lastSync;
  int _tick = 0;
  DateTime? lastBackup;

  /// Otomatik takip: son 14 günün kayıtları ve kişisel bağlantı kodu.
  List<AppEvent> usageEvents = const [];
  bool usageReady = false; // tablo kurulu ve okundu
  String? ingestToken;

  // -------------------------------------------------------------------------
  // Başlatma
  // -------------------------------------------------------------------------

  Future<void> init(AppState state) async {
    _state = state;
    try {
      _prefs = await SharedPreferences.getInstance();
      final cfg = _prefs!.getString(_cfgKey);
      if (cfg != null) {
        final j = jsonDecode(cfg) as Map<String, dynamic>;
        url = (j['url'] ?? '') as String;
        anonKey = (j['key'] ?? '') as String;
      }
      _applied.addAll((_prefs!.getStringList(_appliedKey) ?? const []).map(int.parse));
    } catch (e) {
      debugPrint('ÇAKIR bulut: ayar okunamadı: $e');
    }
    if (!configured) {
      notifyListeners();
      return;
    }
    try {
      await Supabase.initialize(url: url, publishableKey: anonKey);
      initialized = true;
    } catch (e) {
      initError = '$e';
      notifyListeners();
      return;
    }
    state.onEvent = _onEvent;
    state.addListener(() {
      _statsDirty = true;
      // Açılıştaki otomatik değişiklikler (plan yenileme vb.) diğer cihazın
      // yeni verisini ezmesin: değişiklik ancak ilk eşitlemeden sonra sayılır.
      if (!_applyingRemote && firstSyncDone) {
        _backupDirty = true;
        _localAt = DateTime.now().toUtc();
        _prefs?.setString(_localAtKey, _localAt!.toIso8601String());
        _syncDebounce?.cancel();
        _syncDebounce = Timer(const Duration(seconds: 5), () {
          if (signedIn) sync();
        });
      }
      // Kilit/alarm durumu Kısayollar'a birkaç saniyede ulaşsın.
      _statsDebounce?.cancel();
      _statsDebounce = Timer(const Duration(seconds: 4), () {
        if (signedIn) pushStats();
      });
    });
    _life = AppLifecycleListener(
      onResume: () {
        _visible = true;
        _wake();
        sync();
      },
      onHide: () {
        _visible = false;
        _ping();
      },
    );
    db!.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.passwordRecovery) {
        recovering = true;
        notifyListeners();
      }
      if (e.event == AuthChangeEvent.signedIn || e.event == AuthChangeEvent.initialSession) {
        if (e.session != null) _onSignedIn();
      } else if (e.event == AuthChangeEvent.signedOut) {
        _onSignedOut();
      }
    }, onError: (Object e) {
      // Ör. eski/başka tarayıcıda istenmiş sıfırlama linki.
      linkError = 'Link açılamadı: süresi dolmuş, kullanılmış ya da başka tarayıcıda istenmiş olabilir. '
          'Aşağıdan "Şifremi unuttum" ile yeni link iste ve bu tarayıcıda aç.';
      debugPrint('ÇAKIR auth link: $e');
      notifyListeners();
    });
    notifyListeners();
  }

  /// E-postadaki link işlenemediyse giriş ekranında gösterilir.
  String? linkError;

  /// Bulut bilgilerini kaydeder. Web'de sayfa yenilenince geçerli olur.
  Future<void> saveConfig(String newUrl, String newKey) async {
    _prefs ??= await SharedPreferences.getInstance();
    if (newUrl.trim().isEmpty) {
      await _prefs!.remove(_cfgKey);
    } else {
      await _prefs!.setString(_cfgKey, jsonEncode({'url': newUrl.trim(), 'key': newKey.trim()}));
    }
  }

  AdminSource adminSource() => isAdmin ? SupabaseAdminSource(db!) : DemoAdminSource();

  // -------------------------------------------------------------------------
  // Giriş
  // -------------------------------------------------------------------------

  Future<void> signIn(String email, String password) => db!.auth.signInWithPassword(email: email.trim(), password: password);

  /// Kayıt. Supabase'de e-posta onayı açıksa kullanıcı önce maildeki linke tıklamalı.
  Future<bool> signUp(String name, String email, String password) async {
    final r = await db!.auth.signUp(email: email.trim(), password: password, data: {'name': name.trim()});
    return r.session != null;
  }

  /// Sıfırlama linki uygulamanın kendi adresine döner (localhost'a değil).
  Future<void> resetPassword(String email) => db!.auth.resetPasswordForEmail(email.trim(), redirectTo: appUrl);

  /// Uygulamanın açık olduğu adres (sorgusuz). Web dışında null.
  static String? get appUrl => kIsWeb ? '${Uri.base.origin}${Uri.base.path}' : null;

  /// Şifre sıfırlama linkiyle gelindi: yeni şifre istenmeli.
  bool recovering = false;

  Future<void> setNewPassword(String password) async {
    await db!.auth.updateUser(UserAttributes(password: password));
    recovering = false;
    notifyListeners();
  }

  Future<void> signOut() async {
    await _ping();
    await db?.auth.signOut();
  }

  Future<void> _onSignedIn() async {
    await refreshProfile();
    if (me == null || blocked) return;
    final st = _state;
    if (st != null && me!.name.isEmpty && st.settings.name.isNotEmpty) {
      await _safe(() => db!.from('profiles').update({'name': st.settings.name}).eq('id', me!.id));
      me!.name = st.settings.name;
    } else if (st != null && st.settings.name.isEmpty && me!.name.isNotEmpty) {
      st.updateSettings((x) => x.name = me!.name);
    }
    await sync();
    firstSyncDone = true;
    notifyListeners();
    await _startSession();
    await pullCommands();
    await pushStats();
    await fetchUsage();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _onTick());
    notifyListeners();
  }

  void _onSignedOut() {
    _timer?.cancel();
    // Başka hesapla girilirse ilk eşitleme baştan yapılsın.
    _syncedAt = null;
    firstSyncDone = false;
    _prefs?.remove(_syncAtKey);
    _sessionId = null;
    me = null;
    inbox.clear();
    usageEvents = const [];
    usageReady = false;
    ingestToken = null;
    notifyListeners();
  }

  Future<void> refreshProfile() async {
    final u = user;
    if (u == null) return;
    final j = await _safe(() => db!.from('profiles').select().eq('id', u.id).maybeSingle());
    me = j == null ? CloudProfile(id: u.id, email: u.email ?? '') : CloudProfile.fromJson(j);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Oturum ve süre takibi
  // -------------------------------------------------------------------------

  String get _platform {
    if (kIsWeb) {
      return switch (defaultTargetPlatform) {
        TargetPlatform.iOS => 'web • iPhone/iPad',
        TargetPlatform.android => 'web • Android',
        _ => 'web • bilgisayar',
      };
    }
    return defaultTargetPlatform.name;
  }

  Future<void> _startSession() async {
    final id = await _safe(() => db!.rpc('start_session', params: {'p_platform': _platform}));
    if (id != null) {
      _sessionId = (id as num).toInt();
      _lastPing = DateTime.now();
    }
  }

  Future<void> _ping() async {
    if (_sessionId == null || !signedIn) return;
    final now = DateTime.now();
    final active = _lastPing == null ? 0 : now.difference(_lastPing!).inSeconds.clamp(0, 300);
    _lastPing = now;
    await _safe(() => db!.rpc('ping', params: {'p_session': _sessionId, 'p_active_sec': active}));
  }

  /// Uygulamaya geri dönüldü: 5 dakikadan uzun ara verildiyse yeni oturum say.
  Future<void> _wake() async {
    if (!signedIn || me == null) return;
    if (_lastPing == null || DateTime.now().difference(_lastPing!).inMinutes >= 5) {
      await _startSession();
    } else {
      await _ping();
    }
    await pullCommands();
    await fetchUsage();
  }

  Future<void> _onTick() async {
    if (!signedIn) return;
    _tick++;
    if (_visible) await _ping();
    if (_tick % 2 == 0) await pullCommands();
    if (_tick % 3 == 0) await fetchUsage();
    if (_tick % 5 == 0 && _statsDirty) await pushStats();
    if (_tick % 2 == 0) await sync();
    if (_tick % 5 == 0) {
      final was = me?.role;
      final wasBlocked = blocked;
      await refreshProfile();
      if (me?.role != was || blocked != wasBlocked) notifyListeners();
    }
  }

  // -------------------------------------------------------------------------
  // Etkinlik ve özet
  // -------------------------------------------------------------------------

  void _onEvent(String kind, Map<String, dynamic> d) {
    if (!signedIn || me == null) return;
    final id = d['id'] as String?;
    _safe(
      () => db!.from('activity').insert({
        'user_id': me!.id,
        'kind': kind,
        'title': d['title'] ?? '',
        'minutes': d['minutes'] ?? 0,
        'questions': d['questions'] ?? 0,
        'correct': d['correct'] ?? 0,
        'wrong': d['wrong'] ?? 0,
        'subject': d['subject'],
        'meta': {
          for (final e in d.entries)
            if (!const {'title', 'minutes', 'questions', 'correct', 'wrong', 'subject', 'id'}.contains(e.key)) e.key: e.value,
        },
      }),
    );
    // Yöneticiden gelen görev/ödev bitti → "yaptı" olarak işaretle.
    if (id != null && id.startsWith('cmd-')) {
      final cid = int.tryParse(id.substring(4));
      if (cid != null) {
        _safe(
          () => db!.from('command_receipts').upsert({
            'command_id': cid,
            'user_id': me!.id,
            'status': 'done',
            'done_at': DateTime.now().toUtc().toIso8601String(),
            'minutes': d['minutes'] ?? 0,
            'questions': d['questions'] ?? 0,
          }),
        );
      }
    }
    _statsDirty = true;
  }

  Future<void> pushStats() async {
    final st = _state;
    if (st == null || me == null) return;
    _statsDirty = false;
    await _safe(
      () => db!.from('profiles').update({'stats': buildStats(st), 'stats_at': DateTime.now().toUtc().toIso8601String()}).eq('id', me!.id),
    );
  }

  // -------------------------------------------------------------------------
  // Komutlar
  // -------------------------------------------------------------------------

  Future<void> pullCommands() async {
    final st = _state;
    if (st == null || me == null) return;
    final rows = await _safe(() => db!.from('commands').select().eq('active', true).order('created_at'));
    if (rows == null) return;
    final rec = await _safe(() => db!.from('command_receipts').select().eq('user_id', me!.id));
    final receipts = {for (final j in rec ?? const []) CloudReceipt.fromJson(j).commandId: CloudReceipt.fromJson(j)};
    final cmds = [for (final j in rows) CloudCommand.fromJson(j)];
    inbox.clear();
    for (final c in cmds) {
      if (c.target != null && c.target != me!.id) continue;
      final r = receipts[c.id];
      if (r == null) {
        _apply(st, c);
        await _safe(() => db!.from('command_receipts').upsert({'command_id': c.id, 'user_id': me!.id, 'status': 'seen'}));
      }
      if (c.kind == 'message' && r?.done != true) inbox.add(c);
    }
    notifyListeners();
  }

  void _apply(AppState st, CloudCommand c) {
    if (_applied.contains(c.id)) return;
    final id = 'cmd-${c.id}';
    switch (c.kind) {
      case 'task':
        if (!st.tasks.any((t) => t.id == id)) {
          st.addTask(
            PlanTask(
              id: id,
              date: c.due ?? today(),
              kind: TaskKind.custom,
              title: c.title,
              subtitle: c.body.isEmpty ? 'Yöneticiden görev' : c.body,
              subjectId: c.subject,
              minutes: c.minutes,
              questions: c.questions,
              auto: false,
            ),
          );
        }
      case 'homework':
        if (!st.homework.any((h) => h.id == id)) {
          st.saveHomework(
            Homework(id: id, title: c.title, due: c.due ?? addDays(today(), 3), subjectId: c.subject, questions: c.questions, note: c.body),
          );
        }
      case 'goal':
        if (c.questions > 0) st.updateSettings((x) => x.weeklyQuestions = c.questions);
    }
    _applied.add(c.id);
    _prefs?.setStringList(_appliedKey, [for (final i in _applied) '$i']);
  }

  /// Mesajı okundu/tamam olarak kapatır.
  Future<void> dismiss(CloudCommand c, {String reply = ''}) async {
    inbox.removeWhere((x) => x.id == c.id);
    notifyListeners();
    await _safe(
      () => db!.from('command_receipts').upsert({
        'command_id': c.id,
        'user_id': me!.id,
        'status': 'done',
        'done_at': DateTime.now().toUtc().toIso8601String(),
        'reply': reply,
      }),
    );
  }

  // -------------------------------------------------------------------------
  // Otomatik takip (Kısayollar)
  // -------------------------------------------------------------------------

  Future<void> fetchUsage() async {
    if (me == null) return;
    try {
      final since = addDays(today(), -14).toUtc().toIso8601String();
      final rows = await db!.from('app_events').select().eq('user_id', me!.id).gte('at', since).order('at').limit(5000);
      usageEvents = [for (final j in rows) AppEvent.fromJson(j)];
      usageReady = true;
    } catch (e) {
      debugPrint('ÇAKIR bulut: takip okunamadı: $e');
      usageReady = false;
    }
    notifyListeners();
  }

  /// Kısayolların kullandığı kişisel kod. [rotate] eskisini geçersiz kılar.
  Future<String?> loadIngestToken({bool rotate = false}) async {
    final t = await _safe(() => db!.rpc('my_ingest_token', params: {'p_rotate': rotate}));
    if (t is String) {
      ingestToken = t;
      notifyListeners();
    }
    return ingestToken;
  }

  /// Kısayolların çağıracağı adres.
  String get ingestUrl => '$url/rest/v1/rpc/log_app_event';

  // -------------------------------------------------------------------------
  // Bulut yedeği
  // -------------------------------------------------------------------------

  Future<bool> uploadBackup() async {
    final st = _state;
    if (st == null || me == null) return false;
    _backupDirty = false;
    final row = await _safe(
      () => db!
          .from('backups')
          .upsert({'user_id': me!.id, 'data': jsonDecode(st.exportBackup()), 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .select('updated_at')
          .single(),
    );
    if (row == null) {
      _backupDirty = true;
      return false;
    }
    _setSynced(DateTime.parse(row['updated_at'] as String).toUtc());
    lastBackup = DateTime.now();
    notifyListeners();
    return true;
  }

  void _setSynced(DateTime at) {
    _syncedAt = at;
    lastSync = DateTime.now();
    _prefs?.setString(_syncAtKey, at.toIso8601String());
  }

  Future<void> _loadSyncMarks() async {
    _prefs ??= await SharedPreferences.getInstance();
    _syncedAt ??= DateTime.tryParse(_prefs!.getString(_syncAtKey) ?? '')?.toUtc();
    _localAt ??= DateTime.tryParse(_prefs!.getString(_localAtKey) ?? '')?.toUtc() ?? _state?.loadedSavedAt?.toUtc();
  }

  /// Cihazlar arası eşitleme: buluttaki veriyle bu cihazdakini BİRLEŞTİRİR,
  /// sonucu hem buraya hem buluta yazar. Hiçbir cihazın verisi ezilmez.
  Future<void> sync() => _running ??= _sync().whenComplete(() => _running = null);
  Future<void>? _running;

  static const _rescueKey = 'cakir_eski_birlesti';

  Future<void> _sync() async {
    final st = _state;
    if (st == null || me == null) return;
    try {
      await _loadSyncMarks();
      final head = await _safe(() => db!.from('backups').select('updated_at').eq('user_id', me!.id).maybeSingle());
      final remoteAt = head == null ? null : DateTime.parse(head['updated_at'] as String).toUtc();
      final localDirty = _localAt != null && (_syncedAt == null || _localAt!.isAfter(_syncedAt!));
      final rescue = _prefs?.getBool(_rescueKey) != true;
      final remoteChanged = remoteAt != null && (_syncedAt == null || remoteAt.isAfter(_syncedAt!.add(const Duration(seconds: 1))));
      if (!remoteChanged && !localDirty && !_backupDirty && !rescue) return;

      var local = st.backupJson();
      // Bir kereye mahsus: önceki sürümün eşitlemesinden önce saklanan veriyi de geri kat.
      if (rescue) {
        final old = _prefs?.getString('cakir_state_v1_eski');
        if (old != null) {
          try {
            local = mergeBackups(local, jsonDecode(old) as Map<String, dynamic>);
          } catch (_) {}
        }
      }
      Map<String, dynamic>? remote;
      if (remoteAt != null) {
        final j = await _safe(() => db!.from('backups').select('data').eq('user_id', me!.id).maybeSingle());
        if (j == null) return; // okunamadı: bir dahaki sefere
        remote = Map<String, dynamic>.from(j['data'] as Map);
      }
      final merged = remote == null ? local : mergeBackups(local, remote);
      if (!sameBackup(merged, st.backupJson())) _applyLocal(merged);
      if (remote == null || !sameBackup(merged, remote)) {
        await uploadBackup();
      } else {
        _backupDirty = false;
        _setSynced(remoteAt!);
      }
      if (rescue) await _prefs?.setBool(_rescueKey, true);
      notifyListeners();
    } catch (e) {
      debugPrint('ÇAKIR eşitleme: $e');
    }
  }

  void _applyLocal(Map<String, dynamic> data) {
    _applyingRemote = true;
    try {
      _state!.importBackup(jsonEncode(data));
    } catch (e) {
      debugPrint('ÇAKIR eşitleme: $e');
    } finally {
      _applyingRemote = false;
    }
  }

  /// Buluttaki yedeğin tarihi (yoksa null).
  Future<DateTime?> backupDate() async {
    final j = await _safe(() => db!.from('backups').select('updated_at').eq('user_id', me!.id).maybeSingle());
    return j == null ? null : DateTime.parse(j['updated_at'] as String).toLocal();
  }

  Future<void> restoreBackup() async {
    final j = await db!.from('backups').select('data, updated_at').eq('user_id', me!.id).maybeSingle();
    if (j == null) throw const FormatException('Bulutta yedek yok.');
    _applyLocal(mergeBackups(_state!.backupJson(), Map<String, dynamic>.from(j['data'] as Map)));
    await uploadBackup();
  }

  // -------------------------------------------------------------------------

  Future<T?> _safe<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('ÇAKIR bulut: $e');
      return null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life?.dispose();
    super.dispose();
  }
}

/// Supabase hata mesajlarını Türkçeleştirir.
String cloudError(Object e) {
  final m = e is AuthException ? e.message : '$e';
  final l = m.toLowerCase();
  if (l.contains('invalid login')) return 'E-posta ya da şifre yanlış.';
  if (l.contains('already registered') || l.contains('already been registered')) return 'Bu e-posta ile zaten kayıt var. Giriş yap.';
  if (l.contains('email not confirmed')) return 'E-postanı onaylaman gerekiyor: gelen kutundaki linke tıkla.';
  if (l.contains('password') && l.contains('6')) return 'Şifre en az 6 karakter olmalı.';
  if (l.contains('rate limit')) return 'Çok fazla deneme yapıldı, birkaç dakika sonra tekrar dene.';
  if (l.contains('failed host lookup') || l.contains('network') || l.contains('xmlhttprequest')) {
    return 'İnternet bağlantısı yok ya da sunucuya ulaşılamıyor.';
  }
  return m;
}
