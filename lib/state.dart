import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'planner.dart';
import 'quiz.dart';
import 'sheet.dart';
import 'lessons.dart';
import 'util.dart';
import 'week.dart';
import 'rank_model.dart';
import 'rank_sim.dart' show TopicWeights;
import 'sport.dart';

/// Tekrar aralıkları (gün): konu bittikten sonra 1, 3, 7, 21 ve 45 gün.
const reviewIntervals = [1, 3, 7, 21, 45];

class TopicStats {
  int minutes = 0;
  int questions = 0;
  int correct = 0;
  int wrong = 0;
}

class AppState extends ChangeNotifier {
  static const _key = 'cakir_state_v1';
  static const _curKey = 'cakir_curriculum_v1';

  SharedPreferences? _prefs;

  /// Bu cihazın kullanım biçimi: 'tablet' (yatay, geniş) ya da 'phone'. Cihaza özeldir, yedeğe girmez.
  String? deviceMode;

  /// Gösterilmiş motivasyon cümlelerinin özetleri (tekrar etmesin diye). Cihaza özeldir.
  final Set<int> motivationSeen = {};

  void setDeviceMode(String mode) {
    deviceMode = mode;
    _prefs?.setString('cakir_device', mode);
    notifyListeners();
  }

  /// Telefon yan çevrilince yatay düzen (soldan menü). Cihaza özeldir, yedeğe girmez.
  bool landscapeLayout = true;

  void setLandscapeLayout(bool on) {
    landscapeLayout = on;
    _prefs?.setBool('cakir_landscape', on);
    notifyListeners();
  }

  /// Animasyonları azalt (kutlama parçacıkları, sayaçlar, geçişler). Cihaza özeldir.
  bool calmMotion = false;

  void setCalmMotion(bool on) {
    calmMotion = on;
    _prefs?.setBool('cakir_calm', on);
    notifyListeners();
  }

  /// Kutlaması gösterilmiş son seviye ve rozetler (yeni olanı kutlamak için). Cihaza özeldir.
  int? seenLevel;
  final Set<String> seenBadges = {};

  void markGameSeen(int level, Iterable<String> badges) {
    seenLevel = level;
    seenBadges
      ..clear()
      ..addAll(badges);
    _prefs?.setInt('cakir_seen_lv', level);
    _prefs?.setStringList('cakir_seen_bd', seenBadges.toList());
  }

  /// Açılış animasyonu bir kez uzun oynar, sonra kısa.
  bool introSeen = false;

  void markIntroSeen() {
    if (introSeen) return;
    introSeen = true;
    _prefs?.setBool('cakir_intro', true);
  }

  void markMotivationSeen(int hash) {
    motivationSeen.add(hash);
    if (motivationSeen.length > 20000) {
      final keep = motivationSeen.skip(motivationSeen.length - 2000).toList();
      motivationSeen
        ..clear()
        ..addAll(keep);
    }
    _prefs?.setStringList('cakir_motiv', [for (final h in motivationSeen) '$h']);
  }

  late Curriculum curriculum;
  Curriculum? _builtin;
  bool customCurriculum = false;
  bool ready = false;

  Settings settings = Settings();
  final Map<String, TopicProgress> progress = {};
  final List<StudyLog> logs = [];
  final List<PlanTask> tasks = [];

  /// Kendi seçtiğin çalışmalar (saat hedefi modu).
  final List<StudyPick> picks = [];
  final List<MockExam> mockExams = [];

  /// Kronometre: çalışıyorsa başlangıç anı; durdurulmuş süre (sn); bölüm sınırları (sn).
  DateTime? swStart;
  int swAcc = 0;
  final List<int> swLaps = [];

  /// Kronometrenin duvar saati aralıkları: [başla, dur, başla, dur, …]; tek sayıdaysa son aralık sürüyor.
  /// Gece yarısını geçen oturumu günlere bölmek ve "bugün" sayacına yalnız bugünkü kısmı katmak için.
  final List<DateTime> swRuns = [];

  /// Bu sürümden önce başlatılmış oturum (aralık kaydı yok): eldekilerden tahmin.
  List<DateTime> _swLegacyRuns() {
    if (!swActive) return const [];
    if (swStart != null) return [swStart!.subtract(Duration(seconds: swAcc))];
    final end = swAt ?? DateTime.now();
    return [end.subtract(Duration(seconds: swAcc)), end];
  }

  /// Kronometrenin çalıştığı duvar saati aralıkları (sürüyorsa sonu şimdi).
  List<(DateTime, DateTime)> get swIntervals {
    if (!swActive) return const [];
    final now = DateTime.now();
    final r = swRuns.isNotEmpty ? swRuns : _swLegacyRuns();
    final closeAt = swRunning ? now : (swAt ?? now);
    return [for (var i = 0; i < r.length; i += 2) (r[i], i + 1 < r.length ? r[i + 1] : (closeAt.isBefore(r[i]) ? r[i] : closeAt))];
  }

  /// Oturumun başladığı an (çalışmıyorsa null).
  DateTime? get swBegan => swIntervals.firstOrNull?.$1;

  /// Kronometredeki sürenin [day] gününe düşen saniyesi (±dk düzeltmeleri orantılı dağıtılır).
  /// Dün başlayıp gece yarısını geçen oturumun yalnız bugünkü kısmı "bugün"e sayılsın diye.
  int swSecondsOn(DateTime day) {
    final sec = swSeconds;
    if (sec <= 0) return 0;
    final iv = swIntervals;
    final all = iv.fold<int>(0, (a, x) => a + x.$2.difference(x.$1).inSeconds);
    if (all <= 0) return sameDay(DateTime.now(), day) ? sec : 0;
    final d0 = dayOf(day), d1 = addDays(d0, 1);
    var inDay = 0;
    for (final (a, b) in iv) {
      final s0 = a.isAfter(d0) ? a : d0, s1 = b.isBefore(d1) ? b : d1;
      if (s1.isAfter(s0)) inDay += s1.difference(s0).inSeconds;
    }
    return (sec * inDay / all).round();
  }

  /// Bölüm adları ve soru sayıları (bölüm sırası → değer). Son eleman çalışan bölüm.
  final Map<int, String> swNames = {};
  final Map<int, int> swQs = {};

  /// Bölüm sınırları (sn): [0, l1, l2, …, şimdi].
  List<(int, int)> get swSegments {
    final b = [0, ...swLaps, swSeconds];
    return [for (var i = 0; i + 1 < b.length; i++) (b[i], b[i + 1])];
  }

  void swLabel(int i, {required String name, required int q}) {
    if (name.trim().isEmpty) {
      swNames.remove(i);
    } else {
      swNames[i] = name.trim();
    }
    if (q <= 0) {
      swQs.remove(i);
    } else {
      swQs[i] = q;
    }
    swAt = DateTime.now();
    _changed();
  }

  /// Kronometrenin en son değiştiği an: eşitlemede en son dokunulan cihazınki geçerli
  /// (bitirip sıfırladığın süre diğer cihazdan geri gelmesin).
  DateTime? swAt;

  int get swSeconds => swAcc + (swStart == null ? 0 : DateTime.now().difference(swStart!).inSeconds);
  bool get swRunning => swStart != null;
  bool get swActive => swRunning || swAcc > 0;

  /// Geri al yığını: kronometrenin önceki halleri (kaydedilmez).
  final List<({bool running, int sec, List<int> laps, DateTime at, List<DateTime> runs})> _swUndo = [];
  bool get swCanUndo => _swUndo.isNotEmpty;

  void _swPush() {
    if (swRuns.isEmpty) swRuns.addAll(_swLegacyRuns());
    _swUndo.add((running: swRunning, sec: swSeconds, laps: [...swLaps], at: DateTime.now(), runs: [...swRuns]));
    if (_swUndo.length > 30) _swUndo.removeAt(0);
  }

  /// Son kronometre işlemini geri alır (başlat, duraklat, bölüm, ±dk, sıfırla).
  /// Çalışırken yapılan işlem geri alınırsa aradan geçen süre de sayılır.
  void swUndo() {
    if (_swUndo.isEmpty) return;
    final x = _swUndo.removeLast();
    if (x.running) {
      final sec = x.sec + DateTime.now().difference(x.at).inSeconds;
      swAcc = 0;
      swStart = DateTime.now().subtract(Duration(seconds: sec));
    } else {
      swStart = null;
      swAcc = x.sec;
    }
    swLaps
      ..clear()
      ..addAll(x.laps);
    swRuns
      ..clear()
      ..addAll(x.runs);
    swAt = DateTime.now();
    _changed();
  }

  void swToggle() {
    _swPush();
    final now = DateTime.now();
    if (swStart == null) {
      swStart = now;
    } else {
      swAcc = swSeconds;
      swStart = null;
    }
    // Aralık listesi her zaman çalışma durumuyla uyumlu: çalışıyorsa tek, duruyorsa çift.
    if (swRuns.length.isOdd != swRunning) swRuns.add(now);
    swAt = now;
    _changed();
  }

  /// Bölüm ayır: şu ana kadarki süre bir bölüm olur.
  void swLap() {
    _swPush();
    final now = swSeconds;
    if (now > (swLaps.isEmpty ? 0 : swLaps.last) + 5) swLaps.add(now);
    swAt = DateTime.now();
    _changed();
  }

  /// Süreyi ileri/geri al (sn).
  void swAdjust(int sec) {
    _swPush();
    final total = (swSeconds + sec).clamp(0, 24 * 3600);
    swAcc = total;
    if (swStart != null) swStart = DateTime.now();
    swLaps.removeWhere((x) => x >= total);
    swNames.removeWhere((k, _) => k > swLaps.length);
    swQs.removeWhere((k, _) => k > swLaps.length);
    swAt = DateTime.now();
    _changed();
  }

  /// [undoable]: "Sıfırla" ile geri alınabilir; kaydedip bitirince geri al yığını temizlenir.
  void swReset({bool undoable = false}) {
    if (undoable) {
      _swPush();
    } else {
      _swUndo.clear();
    }
    swStart = null;
    swAcc = 0;
    swLaps.clear();
    swRuns.clear();
    if (!undoable) {
      swNames.clear();
      swQs.clear();
    }
    swAt = DateTime.now();
    _changed();
  }

  /// Haftalık planlar (planlama gününde yapılır).
  final List<WeekPlan> weekPlans = [];

  /// Dışarıdan (eklentiler) değişiklik bildir: kaydet ve ekranı yenile.
  void notifyChanged() => _changed();

  /// Konu rehberleri (assets/guides.json).
  final Map<String, TopicGuide> guides = {};

  /// Okul sınavları ve notları.
  final List<SchoolExam> schoolExams = [];

  /// Ders saati değişiklikleri: ders adı → haftalık saat.
  final Map<String, int> courseHours = {};

  /// Devamsızlık (gün): özürlü, özürsüz.
  double absentExcused = 0, absentUnexcused = 0;

  /// Geçmiş yılların yıl sonu ortalamaları: sınıf → ortalama.
  final Map<int, double> yearAverages = {};

  /// Haftalık program (okul, dershane, kütüphane…).
  final List<RoutineBlock> routine = defaultRoutine();

  /// Dershane / koç ödevleri.
  final List<Homework> homework = [];

  /// Okulda bu hafta: ders id → hocanın işlediği konu.
  final Map<String, SchoolMark> school = {};

  final Map<String, TopicStats> _stats = {};
  bool _statsDirty = true;

  /// Bulut bağlantısı için olay dinleyicisi (görev bitti, soru girildi...).
  void Function(String kind, Map<String, dynamic> data)? onEvent;

  void _emit(String kind, Map<String, dynamic> data) {
    try {
      onEvent?.call(kind, data);
    } catch (e) {
      debugPrint('ÇAKIR: olay gönderilemedi: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Yükleme / kaydetme
  // -------------------------------------------------------------------------

  Future<void> load() async {
    final raw = await rootBundle.loadString('assets/curriculum.json');
    _builtin = Curriculum.fromJson(jsonDecode(raw));
    curriculum = _builtin!;
    try {
      TopicWeights.instance ??= TopicWeights.parse(await rootBundle.loadString('assets/topic_weights.json'));
    } catch (e) {
      debugPrint('ÇAKIR: konu soru verisi okunamadı: $e');
    }
    try {
      YksData.instance ??= YksData.parse(await rootBundle.loadString('assets/yks_data.json'));
    } catch (e) {
      debugPrint('ÇAKIR: sıralama verisi okunamadı: $e');
    }
    try {
      final g = jsonDecode(await rootBundle.loadString('assets/guides.json')) as Map<String, dynamic>;
      guides.addAll({
        for (final e in (g['topics'] as Map<String, dynamic>).entries) e.key: TopicGuide.fromJson(e.value as Map<String, dynamic>),
      });
    } catch (e) {
      debugPrint('ÇAKIR: rehberler okunamadı: $e');
    }
    try {
      _prefs = await SharedPreferences.getInstance();
      deviceMode = _prefs!.getString('cakir_device');
      landscapeLayout = _prefs!.getBool('cakir_landscape') ?? true;
      calmMotion = _prefs!.getBool('cakir_calm') ?? false;
      introSeen = _prefs!.getBool('cakir_intro') ?? false;
      seenLevel = _prefs!.getInt('cakir_seen_lv');
      seenBadges.addAll(_prefs!.getStringList('cakir_seen_bd') ?? const <String>[]);
      motivationSeen.addAll([for (final h in _prefs!.getStringList('cakir_motiv') ?? const <String>[]) ?int.tryParse(h)]);
      final custom = _prefs!.getString(_curKey);
      if (custom != null) {
        final cj = jsonDecode(custom) as Map<String, dynamic>;
        if (((cj['version'] ?? 1) as int) >= 2) {
          curriculum = Curriculum.fromJson(cj);
          customCurriculum = true;
        } else {
          // Eski (Maarif öncesi taslak) konu ağacı: yenisine geç.
          await _prefs!.remove(_curKey);
        }
      }
      final s = _prefs!.getString(_key);
      if (s != null) {
        final j = migrateTopicIds(jsonDecode(s), curriculum) as Map<String, dynamic>;
        loadedSavedAt = DateTime.tryParse((j['savedAt'] ?? '') as String);
        _restore(j);
        if (_migrateUi()) unawaited(_save());
      }
    } catch (e) {
      debugPrint('ÇAKIR: kayıt okunamadı: $e');
    }
    ready = true;
    notifyListeners();
  }

  /// Kayıttaki eski konu kimliklerini yeni konu ağacındaki karşılıklarına çevirir.
  /// Aynı yeni konuya birden çok eski konu düşerse ilerlemesi en ileri olan kalır.
  static dynamic migrateTopicIds(dynamic j, Curriculum c) {
    if (c.aliases.isEmpty) return j;
    String map(String v) => c.topicById.containsKey(v) ? v : (c.aliases[v] ?? v);
    dynamic walk(dynamic x) {
      if (x is String) return map(x);
      if (x is List) return [for (final e in x) walk(e)];
      if (x is Map) {
        final out = <String, dynamic>{};
        for (final e in x.entries) {
          final k = map(e.key as String);
          final v = walk(e.value);
          final prev = out[k];
          if (prev is Map && v is Map && ((v['s'] ?? 0) as int) <= ((prev['s'] ?? 0) as int)) continue;
          out[k] = v;
        }
        return out;
      }
      return x;
    }

    return walk(j);
  }

  void _restore(Map<String, dynamic> j) {
    settings = Settings.fromJson((j['settings'] ?? <String, dynamic>{}) as Map<String, dynamic>);
    progress
      ..clear()
      ..addAll({
        for (final e in ((j['progress'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries)
          e.key: TopicProgress.fromJson(e.value as Map<String, dynamic>),
      });
    logs
      ..clear()
      ..addAll([for (final l in (j['logs'] ?? const [])) StudyLog.fromJson(l)]);
    tasks
      ..clear()
      ..addAll([for (final t in (j['tasks'] ?? const [])) PlanTask.fromJson(t)]);
    picks
      ..clear()
      ..addAll([for (final x in (j['in'] ?? const [])) StudyPick.fromJson(x as Map<String, dynamic>)]);
    mockExams
      ..clear()
      ..addAll([for (final m in (j['exams'] ?? const [])) MockExam.fromJson(m)]);
    reviews
      ..clear()
      ..addAll({
        for (final e in ((j['rv'] ?? const <String, dynamic>{}) as Map).entries)
          '${e.key}': WrongReview.fromJson(Map<String, dynamic>.from(e.value as Map)),
      });
    final sw = j['sw'] as Map<String, dynamic>?;
    swStart = sw == null ? null : DateTime.tryParse((sw['s'] ?? '') as String);
    swAcc = sw == null ? 0 : (sw['a'] ?? 0) as int;
    swLaps
      ..clear()
      ..addAll([for (final x in (sw?['l'] ?? const [])) x as int]);
    swRuns
      ..clear()
      ..addAll([for (final x in (sw?['r'] ?? const [])) ?DateTime.tryParse('$x')]);
    swNames
      ..clear()
      ..addAll({for (final e in ((sw?['n'] ?? const {}) as Map).entries) int.parse('${e.key}'): '${e.value}'});
    swQs
      ..clear()
      ..addAll({for (final e in ((sw?['q'] ?? const {}) as Map).entries) int.parse('${e.key}'): e.value as int});
    swAt = DateTime.tryParse('${j['swt'] ?? ''}');
    dayTargets
      ..clear()
      ..addAll({for (final e in ((j['dt'] ?? const <String, dynamic>{}) as Map).entries) '${e.key}': (e.value as num).toInt()});
    weekPlans
      ..clear()
      ..addAll([for (final w in (j['wk'] ?? const [])) WeekPlan.fromJson(w as Map<String, dynamic>)]);
    schoolExams
      ..clear()
      ..addAll([for (final x in (j['sx'] ?? const [])) SchoolExam.fromJson(x)]);
    courseHours
      ..clear()
      ..addAll({for (final e in ((j['ch'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) e.key: e.value as int});
    final dv = (j['dv'] ?? const [0, 0]) as List;
    absentExcused = (dv[0] as num).toDouble();
    absentUnexcused = (dv[1] as num).toDouble();
    yearAverages
      ..clear()
      ..addAll({
        for (final e in ((j['ys'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) int.parse(e.key): (e.value as num).toDouble(),
      });
    if (j['rt'] != null) {
      routine
        ..clear()
        ..addAll([for (final b in j['rt'] as List) RoutineBlock.fromJson(b as Map<String, dynamic>)]);
    }
    homework
      ..clear()
      ..addAll([for (final h in (j['hw'] ?? const [])) Homework.fromJson(h as Map<String, dynamic>)]);
    school
      ..clear()
      ..addAll({
        for (final e in ((j['school'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries)
          e.key: SchoolMark.fromJson(e.value as Map<String, dynamic>),
      });
    sportLogs
      ..clear()
      ..addAll([for (final x in (j['spl'] ?? const [])) SportLog.fromJson(x as Map<String, dynamic>)]);
    bodyLogs
      ..clear()
      ..addAll([for (final x in (j['bdy'] ?? const [])) BodyLog.fromJson(x as Map<String, dynamic>)]);
    readPages
      ..clear()
      ..addAll({for (final e in ((j['rdp'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) e.key: e.value as int});
    lessons
      ..clear()
      ..addAll([for (final x in (j['cl'] ?? const [])) ClassLesson.fromJson(Map<String, dynamic>.from(x as Map))]);
    sheets
      ..clear()
      ..addAll([for (final x in (j['sh'] ?? const [])) WeekSheet.fromJson(Map<String, dynamic>.from(x as Map))]);
    deleted
      ..clear()
      ..addAll({for (final e in ((j['del'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) e.key: e.value as String});
    // Hafta cumartesiden başlar (dershane ödevleri cumartesiden döner): eski pazar/pazartesi
    // haftaları bir kez yeni haftalara taşınır.
    if (settings.weekStartV < 1) {
      reanchorWeeks(this, DateTime.saturday);
      settings.planDay = DateTime.saturday;
      settings.weekStartV = 1;
    }
    _statsDirty = true;
  }

  Map<String, dynamic> toJson() => {
    'app': 'cakir',
    'version': 1,
    'savedAt': DateTime.now().toIso8601String(),
    'settings': settings.toJson(),
    if (weekPlans.isNotEmpty) 'wk': [for (final w in weekPlans) w.toJson()],
    if (swActive) 'sw': {if (swStart != null) 's': swStart!.toIso8601String(), 'a': swAcc, if (swLaps.isNotEmpty) 'l': swLaps,
      if (swRuns.isNotEmpty) 'r': [for (final d in swRuns) d.toIso8601String()],
      if (swNames.isNotEmpty) 'n': {for (final e in swNames.entries) '${e.key}': e.value},
      if (swQs.isNotEmpty) 'q': {for (final e in swQs.entries) '${e.key}': e.value}},
    if (swAt != null) 'swt': swAt!.toIso8601String(),
    if (dayTargets.isNotEmpty) 'dt': dayTargets,
    'progress': {
      for (final e in progress.entries)
        if (!e.value.isEmpty) e.key: e.value.toJson(),
    },
    'logs': [for (final l in logs) l.toJson()],
    'tasks': [for (final t in tasks) t.toJson()],
    if (picks.isNotEmpty) 'in': [for (final x in picks) x.toJson()],
    'exams': [for (final m in mockExams) m.toJson()],
    // Silinen kaydın / denemenin kontrolü yazılmaz (geri alınırsa bellekte durur, yeniden yazılır).
    if (reviews.isNotEmpty) 'rv': () {
      final ids = {for (final l in logs) l.id, for (final m in mockExams) m.id};
      return {for (final e in reviews.entries) if (ids.contains(e.key)) e.key: e.value.toJson()};
    }(),
    'school': {for (final e in school.entries) e.key: e.value.toJson()},
    'sx': [for (final x in schoolExams) x.toJson()],
    if (courseHours.isNotEmpty) 'ch': courseHours,
    'rt': [for (final b in routine) b.toJson()],
    if (absentExcused + absentUnexcused > 0) 'dv': [absentExcused, absentUnexcused],
    if (yearAverages.isNotEmpty) 'ys': {for (final e in yearAverages.entries) '${e.key}': e.value},
    if (homework.isNotEmpty) 'hw': [for (final h in homework) h.toJson()],
    if (sportLogs.isNotEmpty) 'spl': [for (final x in sportLogs) x.toJson()],
    if (bodyLogs.isNotEmpty) 'bdy': [for (final x in bodyLogs) x.toJson()],
    if (readPages.isNotEmpty) 'rdp': readPages,
    if (sheets.isNotEmpty) 'sh': [for (final w in sheets) w.toJson()],
    if (lessons.isNotEmpty) 'cl': [for (final l in lessons) l.toJson()],
    if (deleted.isNotEmpty) 'del': deleted,
  };

  /// Okul ve dershane ders saatleri (kendi çalışmandan ayrı).
  final List<ClassLesson> lessons = [];

  /// O gün o yerin derslerini yenileriyle değiştirir (aynı günü iki kez yapıştırınca çift olmasın).
  void saveLessonDay(DateTime day, String place, List<ClassLesson> items) {
    final old = [for (final l in lessons) if (sameDay(l.date, day) && l.place == place) l.id];
    lessons.removeWhere((l) => old.contains(l.id));
    _forget(old);
    lessons.addAll(items);
    lessons.sort((a, b) => a.date.compareTo(b.date));
    _changed();
  }

  void removeLesson(String id) {
    lessons.removeWhere((l) => l.id == id);
    _forget([id]);
    _changed();
  }

  void rateLesson(ClassLesson l, int r) {
    l.rating = l.rating == r ? 0 : r;
    _changed();
  }

  /// Dershane haftalık çizelgeleri.
  final List<WeekSheet> sheets = [];

  void saveSheet(WeekSheet w) {
    final old = sheets.where((x) => x.id == w.id || sameDay(x.start, w.start)).map((x) => x.id).toList();
    sheets.removeWhere((x) => old.contains(x.id));
    if (old.isNotEmpty && !old.contains(w.id)) _forget(old);
    sheets
      ..add(w)
      ..sort((a, b) => a.start.compareTo(b.start));
    // 10 haftadan eskileri tutma.
    while (sheets.length > 10) {
      _forget([sheets.first.id]);
      sheets.removeAt(0);
    }
    _changed();
  }

  void removeSheet(String id) {
    sheets.removeWhere((x) => x.id == id);
    _forget([id]);
    _changed();
  }

  void toggleSheetItem(WeekSheet w, SheetItem x) {
    x.done = !x.done;
    _changed();
  }

  /// Spor: antrenman kayıtları, vücut ölçümleri; kitap okuma sayfaları (gün → sayfa).
  final List<SportLog> sportLogs = [];
  final List<BodyLog> bodyLogs = [];
  final Map<String, int> readPages = {};

  void addSportLog(SportLog l) {
    sportLogs.add(l);
    _changed();
  }

  void addBodyLog(BodyLog b) {
    bodyLogs
      ..removeWhere((x) => sameDay(x.date, b.date))
      ..add(b)
      ..sort((a, c) => a.date.compareTo(c.date));
    _changed();
  }

  void removeBodyLog(String id) {
    bodyLogs.removeWhere((x) => x.id == id);
    _forget([id]);
    _changed();
  }

  void setReadPages(String day, int pages) {
    if (pages <= 0) {
      readPages.remove(day);
    } else {
      readPages[day] = pages;
    }
    _changed();
  }

  /// Silinen kayıtların kimlikleri (eşitlemede diğer cihazdan geri gelmesin).
  final Map<String, String> deleted = {};

  void _forget(Iterable<String> ids) {
    final now = DateTime.now().toIso8601String();
    for (final id in ids) {
      deleted[id] = now;
    }
  }

  /// Eşitleme için tam yedek (JSON nesnesi).
  Map<String, dynamic> backupJson() => jsonDecode(exportBackup()) as Map<String, dynamic>;

  /// Bu cihazdaki kaydın son yazılma anı (yüklemede okunur; eşitleme için).
  DateTime? loadedSavedAt;

  /// Verinin büyüklüğü: ilk eşitlemede hangi cihazın verisi "asıl" sayılacak.
  int get contentScore => tasks.length + picks.length + logs.length + progress.length + mockExams.length + homework.length + schoolExams.length;

  void _changed() {
    _statsDirty = true;
    notifyListeners();
    _save();
  }

  Future<void> _save() async {
    try {
      await _prefs?.setString(_key, jsonEncode(toJson()));
    } catch (e) {
      debugPrint('ÇAKIR: kaydedilemedi: $e');
    }
  }

  /// Yedek metni (JSON). Müfredat özelse o da eklenir.
  String exportBackup() {
    final j = toJson();
    if (customCurriculum) j['curriculum'] = curriculum.toJson();
    return const JsonEncoder.withIndent(' ').convert(j);
  }

  /// Yedekten geri yükler. Hata olursa açıklayıcı bir istisna fırlatır.
  void importBackup(String text) {
    final j = jsonDecode(text.trim());
    if (j is! Map<String, dynamic> || j['app'] != 'cakir') {
      throw const FormatException('Bu bir ÇAKIR yedeği değil.');
    }
    final cur = j['curriculum'];
    if (cur is Map<String, dynamic> && ((cur['version'] ?? 1) as int) >= 2) {
      setCurriculum(Curriculum.fromJson(cur), save: false);
    }
    _restore(migrateTopicIds(j, curriculum) as Map<String, dynamic>);
    _changed();
  }

  void resetAll() {
    _forget([
      for (final x in tasks) x.id,
      for (final x in picks) x.id,
      for (final x in logs) x.id,
      for (final x in mockExams) x.id,
      for (final x in homework) x.id,
      for (final x in schoolExams) x.id,
    ]);
    settings = Settings(onboarded: true, weekStartV: 1);
    progress.clear();
    logs.clear();
    tasks.clear();
    weekPlans.clear();
    picks.clear();
    mockExams.clear();
    school.clear();
    schoolExams.clear();
    courseHours.clear();
    routine
      ..clear()
      ..addAll(defaultRoutine());
    homework.clear();
    absentExcused = 0;
    absentUnexcused = 0;
    yearAverages.clear();
    _changed();
  }

  // -------------------------------------------------------------------------
  // Rehber, kontrol listesi, okulda bu hafta
  // -------------------------------------------------------------------------

  TopicGuide? guideOf(String topicId) => guides[topicId];

  /// Konunun kontrol listesi — soruyla ölçülebilen beceriler: rehberdeki maddeler, yoksa
  /// programın kazanımları, o da yoksa konuya özel basamaklar (temel → zor → ÖSYM tarzı).
  List<String> checklistOf(String topicId) {
    final g = guides[topicId];
    if (g != null && g.checklist.isNotEmpty) return g.checklist;
    if (!identical(_skillsOf, curriculum)) {
      _skills.clear();
      _skillsOf = curriculum;
    }
    return _skills[topicId] ??= () {
      final t = curriculum.topicById[topicId];
      if (t == null) return genericChecklist;
      if (t.outcomes.length >= 2) {
        return [for (final k in t.outcomes.take(8)) k.text.length > 140 ? '${k.text.substring(0, 137)}…' : k.text];
      }
      return skillLadder(t.name);
    }();
  }

  final Map<String, List<String>> _skills = {};
  Object? _skillsOf;

  ({int done, int total}) checklistProgress(String topicId) {
    final list = checklistOf(topicId);
    final checks = progress[topicId]?.checks ?? const <int>{};
    return (done: checks.where((i) => i < list.length).length, total: list.length);
  }

  /// Konu testinin sonucunu işler: madde puanları, işaretler, seviye ve çalışma kaydı.
  void recordQuiz(Topic t, Map<int, ({int correct, int asked})> result, {required int minutes}) {
    if (result.isEmpty) return;
    final p = progressOf(t.id);
    for (final e in result.entries) {
      p.qz[e.key] = blendItemScore(p.qz[e.key], e.value.correct, e.value.asked);
    }
    p.qzAt = DateTime.now();
    final n = checklistOf(t.id).length;
    p.checks
      ..clear()
      ..addAll([for (var i = 0; i < n; i++) if (itemMastered(p.qz[i] ?? 0)) i]);
    if (p.status == TopicStatus.none) p.status = TopicStatus.studying;
    final c = result.values.fold<int>(0, (a, r) => a + r.correct);
    final q = result.values.fold<int>(0, (a, r) => a + r.asked);
    logs.add(StudyLog(
      id: '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}q',
      date: DateTime.now(),
      topicId: t.id,
      subjectId: t.subject.id,
      questions: q,
      correct: c,
      wrong: q - c,
      minutes: minutes,
      note: 'Konu testi',
    ));
    _statsDirty = true;
    p.level = levelFromMastery(baseMasteryOf(t));
    p.levelAt = DateTime.now();
    _changed();
  }

  void toggleCheck(String topicId, int index) {
    final p = progressOf(topicId);
    if (!p.checks.remove(index)) p.checks.add(index);
    if (p.status == TopicStatus.none && p.checks.isNotEmpty) p.status = TopicStatus.studying;
    _changed();
  }

  void setSchoolTopic(String subjectId, String? topicId) {
    if (topicId == null) {
      school.remove(subjectId);
    } else {
      school[subjectId] = SchoolMark(topicId, DateTime.now());
    }
    _changed();
  }

  void saveSchoolExam(SchoolExam x) {
    schoolExams.removeWhere((e) => e.id == x.id);
    schoolExams.add(x);
    schoolExams.sort((a, b) => a.date.compareTo(b.date));
    _changed();
  }

  /// Aynı ders/dönem/sınav varsa günceller, yoksa ekler. [keepScore]: var olan
  /// not ve tarih korunur, yalnız boş alanlar ve kazanımlar doldurulur (OYS).
  SchoolExam mergeSchoolExam(SchoolExam x, {bool keepScore = false}) {
    SchoolExam? old;
    for (final e in schoolExams) {
      if (e.course == x.course && e.term == x.term && e.kind == x.kind && e.no == x.no) old = e;
    }
    if (old == null) {
      saveSchoolExam(x);
      return x;
    }
    if (x.score != null && (!keepScore || old.score == null)) old.score = x.score;
    if (!keepScore) old.date = x.date;
    if (x.outcomes.isNotEmpty) old.outcomes = x.outcomes;
    if (x.topicIds.isNotEmpty) old.topicIds = x.topicIds;
    if (old.topicIds.isEmpty) old.topicIds = {for (final o in old.outcomes) ?o.topicId}.toList();
    _changed();
    return old;
  }

  void removeSchoolExam(String id) {
    schoolExams.removeWhere((e) => e.id == id);
    _forget([id]);
    _changed();
  }

  void setAttendance(double excused, double unexcused) {
    absentExcused = excused;
    absentUnexcused = unexcused;
    _changed();
  }

  void setYearAverage(int grade, double? avg) {
    if (avg == null) {
      yearAverages.remove(grade);
    } else {
      yearAverages[grade] = avg;
    }
    _changed();
  }

  void setCourseHours(String course, int hours) {
    courseHours[course] = hours;
    _changed();
  }

  bool isSchoolTopic(String topicId) => school.values.any((m) => m.topicId == topicId);

  /// Konuya en son ne zaman çalışıldı (kayıt ya da tamamlanan görev).
  DateTime? lastActivity(String topicId) {
    DateTime? last;
    for (final l in logs) {
      if (l.topicId == topicId && (last == null || l.date.isAfter(last))) last = l.date;
    }
    for (final t in tasks) {
      if (t.done && t.topicIds.contains(topicId) && (last == null || t.date.isAfter(last))) last = t.date;
    }
    return last;
  }

  // -------------------------------------------------------------------------
  // Müfredat
  // -------------------------------------------------------------------------

  void setCurriculum(Curriculum c, {bool save = true}) {
    curriculum = c;
    customCurriculum = true;
    _prefs?.setString(_curKey, jsonEncode(c.toJson()));
    if (save) _changed();
  }

  void restoreBuiltinCurriculum() {
    if (_builtin == null) return;
    curriculum = _builtin!;
    customCurriculum = false;
    _prefs?.remove(_curKey);
    _changed();
  }

  /// CSV / sekmeli metinden konu ekler.
  /// Sütunlar: sınav, ders, sınıf, ünite, konu, [kod], [dk], [soru]
  /// Dönen değer: eklenen konu sayısı.
  int importTopicsCsv(String text) {
    final data = curriculum.toJson();
    final exams = (data['exams'] as List).cast<Map<String, dynamic>>();
    var added = 0;
    for (final rawLine in const LineSplitter().convert(text)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final sep = line.contains('\t') ? '\t' : (line.contains(';') ? ';' : ',');
      final cols = [for (final c in line.split(sep)) c.trim().replaceAll('"', '')];
      if (cols.length < 5) continue;
      final examName = cols[0].toUpperCase();
      if (examName == 'SINAV' || examName == 'SINAV') continue; // başlık satırı
      final grade = int.tryParse(cols[2]) ?? 0;

      var exam = exams.firstWhere(
        (e) => (e['name'] as String).toUpperCase() == examName,
        orElse: () {
          final e = <String, dynamic>{'id': fold(examName), 'name': examName, 'stage': '', 'subjects': <dynamic>[]};
          exams.add(e);
          return e;
        },
      );
      final subjects = (exam['subjects'] as List).cast<Map<String, dynamic>>();
      var subject = subjects.firstWhere(
        (s) => fold(s['name'] as String) == fold(cols[1]),
        orElse: () {
          final s = <String, dynamic>{
            'id': '${exam['id']}-${fold(cols[1]).replaceAll(RegExp(r'[^a-z0-9]'), '')}',
            'name': cols[1],
            'short': cols[1].length >= 3 ? cols[1].substring(0, 3).toUpperCase() : cols[1],
            'color': '64748B',
            'minutes': 50,
            'questions': 30,
            'fields': <String>[],
            'units': <dynamic>[],
          };
          subjects.add(s);
          return s;
        },
      );
      final units = (subject['units'] as List).cast<Map<String, dynamic>>();
      var unit = units.firstWhere(
        (u) => u['grade'] == grade && fold(u['name'] as String) == fold(cols[3]),
        orElse: () {
          final no = units.where((u) => u['grade'] == grade).length + 1;
          final u = <String, dynamic>{'grade': grade, 'no': no, 'name': cols[3], 'topics': <dynamic>[]};
          units.add(u);
          return u;
        },
      );
      final topics = (unit['topics'] as List).cast<Map<String, dynamic>>();
      if (topics.any((t) => fold(t['name'] as String) == fold(cols[4]))) continue;
      final code = cols.length > 5 && cols[5].isNotEmpty
          ? cols[5]
          : '${grade == 0 ? (subject['short'] as String).substring(0, 1) : grade}.${unit['no']}.${topics.length + 1}';
      topics.add({
        'id': '${subject['id']}-${newId()}',
        'code': code,
        'name': cols[4],
        if (cols.length > 6 && int.tryParse(cols[6]) != null) 'minutes': int.parse(cols[6]),
        if (cols.length > 7 && int.tryParse(cols[7]) != null) 'questions': int.parse(cols[7]),
      });
      added++;
    }
    if (added > 0) setCurriculum(Curriculum.fromJson(data));
    return added;
  }

  // -------------------------------------------------------------------------
  // Konu ilerlemesi
  // -------------------------------------------------------------------------

  TopicProgress progressOf(String topicId) => progress.putIfAbsent(topicId, () => TopicProgress());

  TopicStatus statusOf(String topicId) => progress[topicId]?.status ?? TopicStatus.none;

  int targetMinutes(Topic t) => progress[t.id]?.targetMinutes ?? t.minutes ?? t.subject.minutes;
  int targetQuestions(Topic t) => progress[t.id]?.targetQuestions ?? t.questions ?? t.subject.questions;

  void setStatus(String topicId, TopicStatus status) {
    final p = progressOf(topicId);
    if (p.status == status) return;
    p.status = status;
    if (status == TopicStatus.done) {
      p.doneAt = DateTime.now();
      p.reviewStage = 0;
      p.nextReview = addDays(today(), reviewIntervals.first);
    } else {
      p.doneAt = null;
      p.nextReview = null;
      p.reviewStage = 0;
    }
    _changed();
  }

  void toggleDone(String topicId) => setStatus(topicId, statusOf(topicId) == TopicStatus.done ? TopicStatus.none : TopicStatus.done);

  void setTargets(String topicId, {int? minutes, int? questions}) {
    final p = progressOf(topicId);
    p.targetMinutes = minutes;
    p.targetQuestions = questions;
    _changed();
  }

  void setNote(String topicId, String note) {
    progressOf(topicId).note = note;
    _changed();
  }

  void _advanceReview(String topicId) {
    final p = progressOf(topicId);
    if (p.status != TopicStatus.done) return;
    p.reviewStage++;
    p.nextReview = p.reviewStage < reviewIntervals.length ? addDays(today(), reviewIntervals[p.reviewStage]) : null;
  }

  /// Konuya hakimiyet 0–1. "Bitti" ya da "bitmedi" değil: kitapta yer kalsa da bildiğin kadar sayılır.
  /// Öncelik: ölçtüğün seviye → kazanım işaretleri → bitti → kontrol listesi/soru ilerlemesi.
  /// Denemelerin düşürdüğüyle birlikte: yüzde denemede kaçtıkça kademeli iner, çalıştıkça geri gelir.
  double masteryOf(Topic t) {
    final b = baseMasteryOf(t);
    if (b == 0) return 0;
    return b * (1 - examHit(t.id).penalty);
  }

  @override
  void notifyListeners() {
    _examHits = null;
    super.notifyListeners();
  }

  Map<String, ExamHit>? _examHits;

  /// Konunun denemelerden yediği düşüş (0–0,7): kaçan soru arttıkça büyür, birden çok denemede
  /// kaçınca katlanır. Denemeden sonra konuya soru/süre girdikçe ya da seviyeyi yeniden ölçünce azalır.
  ExamHit examHit(String topicId) => (_examHits ??= _buildExamHits())[topicId] ?? const ExamHit(0, 0, 0, {});

  Map<String, ExamHit> _buildExamHits() {
    final byTopic = <String, List<StudyLog>>{};
    for (final l in logs) {
      if (l.topicId != null) byTopic.putIfAbsent(l.topicId!, () => []).add(l);
    }
    final pens = <String, Map<String, double>>{};
    final missed = <String, int>{}, count = <String, int>{};
    for (final m in mockExams) {
      final d0 = dayOf(m.date);
      for (final e in m.missed.entries) {
        missed[e.key] = (missed[e.key] ?? 0) + e.value;
        count[e.key] = (count[e.key] ?? 0) + 1;
        // 1 soru %17, 3 soru %31, 5+ soru %45.
        var pen = math.min(0.45, 0.10 + 0.07 * e.value);
        var q = 0, mins = 0;
        for (final l in byTopic[e.key] ?? const <StudyLog>[]) {
          if (l.date.isBefore(d0)) continue;
          q += l.questions;
          mins += l.minutes;
        }
        final r = (q / 30 + mins / 120).clamp(0.0, 1.0);
        pen *= 1 - 0.8 * r;
        // Deneme sonucunu girdikten sonra seviyesini yeniden ölçtüyse düşüşün yarısı kalkar.
        final la = progress[e.key]?.levelAt;
        final entered = m.addedAt ?? d0;
        if (la != null && la.isAfter(entered)) pen *= 0.5;
        pens.putIfAbsent(e.key, () => {})[m.id] = pen;
      }
    }
    return {
      for (final e in pens.entries)
        e.key: ExamHit(
          math.min(0.7, 1 - e.value.values.fold(1.0, (a, v) => a * (1 - v))),
          missed[e.key]!,
          count[e.key]!,
          e.value,
        ),
    };
  }

  /// Konu testindeki maddeler (0–1 ortalama, çözülmemiş madde 0 sayılır) — test yoksa null.
  double? quizScoreOf(Topic t) {
    final p = progress[t.id];
    if (p == null || p.qz.isEmpty) return null;
    final n = checklistOf(t.id).length;
    if (n == 0) return null;
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += p.qz[i] ?? 0;
    }
    return sum / n;
  }

  /// Yaptıkların: bu konuya girdiğin sorular, hedefe göre hacim × başarı.
  double practiceScoreOf(Topic t) {
    final st = statsOf(t.id);
    final tq = targetQuestions(t);
    if (st.questions == 0 || tq == 0) return 0;
    final vol = (st.questions / tq).clamp(0.0, 1.0);
    final acc = st.correct + st.wrong == 0 ? 0.6 : st.correct / (st.correct + st.wrong);
    return (vol * acc).clamp(0.0, 1.0);
  }

  /// Denemeler hesaba katılmadan hakimiyet 0–1.
  double baseMasteryOf(Topic t) {
    final p = progress[t.id];
    if (p == null) return 0;
    // Konu testi yapıldıysa yüzde ondan gelir (kendi işaretin değil, yapabildiklerin).
    final qs = quizScoreOf(t);
    if (qs != null) return (qs * 0.85 + practiceScoreOf(t) * 0.15).clamp(0.0, 1.0);
    if (p.level != null) {
      final lv = p.level! / 4;
      return p.status == TopicStatus.done ? (lv < .75 ? .75 : lv) : lv;
    }
    if (p.kz.isNotEmpty) {
      final total = t.outcomes.isEmpty ? p.kz.length : t.outcomes.length;
      final sum = p.kz.values.fold<int>(0, (a, v) => a + v);
      final r = sum / (2 * total);
      return p.status == TopicStatus.done ? (r < .75 ? .75 : r) : r.clamp(0, 1).toDouble();
    }
    if (p.status == TopicStatus.done) return 1;
    if (p.status == TopicStatus.none && p.checks.isEmpty) return 0;
    final total = checklistOf(t.id).length;
    final ck = p.checks.length / total;
    final tq = targetQuestions(t);
    final q = tq == 0 ? 0.0 : (statsOf(t.id).questions / tq).clamp(0, 1).toDouble();
    final v = [ck * .8, q * .6, p.status == TopicStatus.studying ? .1 : 0.0].reduce((a, b) => a > b ? a : b);
    return v.clamp(0, .9).toDouble();
  }

  /// Seviyeyi kaydeder (mini test ya da elle). 4 → konu bitti sayılır.
  void setLevel(String topicId, int? level) {
    final p = progressOf(topicId);
    p.level = level;
    p.levelAt = DateTime.now();
    if (level != null && level >= 1 && p.status == TopicStatus.none) p.status = TopicStatus.studying;
    _changed();
  }

  /// Konuya anlatım videosu sabitler (boş link → kaldırır).
  void setTopicVideo(String topicId, String url, {String title = '', int? minutes}) {
    final p = progressOf(topicId);
    p.video = url.trim();
    p.videoTitle = p.video.isEmpty ? '' : title.trim();
    p.videoMin = p.video.isEmpty ? null : minutes;
    _changed();
  }

  /// Konunun videosu: sabitlediğin, yoksa YouTube araması.
  ({String url, String label, int? minutes, bool pinned}) videoFor(Topic t) {
    final p = progress[t.id];
    if (p != null && p.video.isNotEmpty) {
      return (url: p.video, label: p.videoTitle.isEmpty ? 'Seçtiğin video' : p.videoTitle, minutes: p.videoMin, pinned: true);
    }
    return (url: youtubeSearchUrl(t), label: 'YouTube\'da "${t.name}" konu anlatımı', minutes: null, pinned: false);
  }

  void setKazanim(String topicId, String code, int? v) {
    final p = progressOf(topicId);
    if (v == null) {
      p.kz.remove(code);
    } else {
      p.kz[code] = v;
    }
    if (p.status == TopicStatus.none && p.kz.values.any((x) => x > 0)) p.status = TopicStatus.studying;
    _changed();
  }

  /// Ölçülmüş (seviye ya da kazanım girilmiş) konu mu?
  bool isMeasured(String topicId) {
    final p = progress[topicId];
    return p != null && (p.level != null || p.kz.isNotEmpty || p.status == TopicStatus.done);
  }

  ({int done, int total, double mastery, int measured}) subjectProgress(Subject s) {
    var done = 0, measured = 0;
    var m = 0.0;
    for (final t in s.topics) {
      if (statusOf(t.id) == TopicStatus.done) done++;
      if (isMeasured(t.id)) measured++;
      m += masteryOf(t);
    }
    final n = s.topicCount;
    return (done: done, total: n, mastery: n == 0 ? 0.0 : m / n, measured: measured);
  }

  ({int done, int total, double mastery, int measured}) examProgress(ExamType e) {
    var done = 0, total = 0, measured = 0;
    var m = 0.0;
    for (final s in visibleSubjects(e)) {
      final p = subjectProgress(s);
      done += p.done;
      total += p.total;
      measured += p.measured;
      m += p.mastery * p.total;
    }
    return (done: done, total: total, mastery: total == 0 ? 0.0 : m / total, measured: measured);
  }

  /// AYT'de seçilen alana göre görünen dersler.
  List<Subject> visibleSubjects(ExamType e) => [
    for (final s in e.subjects)
      if (s.fields.isEmpty || s.fields.contains(settings.field)) s,
  ];

  List<Topic> dueReviews(DateTime day) {
    final out = <Topic>[];
    for (final e in progress.entries) {
      final nr = e.value.nextReview;
      if (e.value.status == TopicStatus.done && nr != null && !dayOf(nr).isAfter(day)) {
        final t = curriculum.topicById[e.key];
        if (t != null) out.add(t);
      }
    }
    out.sort((a, b) => progress[a.id]!.nextReview!.compareTo(progress[b.id]!.nextReview!));
    return out;
  }

  // -------------------------------------------------------------------------
  // Çalışma kayıtları ve istatistik
  // -------------------------------------------------------------------------

  void addLog(StudyLog log) {
    logs.add(log);
    _changed();
  }

  /// Yanlış kontrolü: kayıt / deneme kimliği → kaçı kontrol edildi, neden, not.
  final Map<String, WrongReview> reviews = {};

  /// Kontrolü kaydeder. Sıfırlansa da silinmez (öbür cihazdaki eski hali geri gelmesin).
  void setReview(String id, WrongReview r) {
    r.at = DateTime.now();
    reviews[id] = r;
    _changed();
  }

  void removeLog(String id) {
    logs.removeWhere((l) => l.id == id);
    _forget([id]);
    _changed();
  }

  /// Kayıtları yenileriyle değiştirir (gün/saat düzeltme, gece yarısında bölme). Eskiler silinmiş
  /// sayılır, yeniler yeni kimlikle eklenir: eşitlemede öbür cihazdaki eski hali geri gelmez.
  void replaceLogs(List<String> oldIds, List<StudyLog> fresh) {
    final ids = oldIds.toSet();
    // Yanlış kontrolü yeni kayda geçer (düzenleyince kaybolmasın): yanlışı en çok olan parçaya.
    final moved = [for (final id in ids) ?reviews.remove(id)];
    if (moved.isNotEmpty && fresh.isNotEmpty) {
      int todo(StudyLog l) => l.correct + l.wrong == 0 ? 0 : l.wrong + math.max(0, l.questions - l.correct - l.wrong);
      final to = fresh.reduce((a, b) => todo(b) > todo(a) ? b : a);
      final why = <String, int>{};
      for (final r in moved) {
        for (final e in r.why.entries) {
          why[e.key] = (why[e.key] ?? 0) + e.value;
        }
      }
      reviews[to.id] = WrongReview(
        done: moved.fold(0, (a, r) => a + r.done),
        why: why,
        note: [for (final r in moved) if (r.note.isNotEmpty) r.note].join(' • '),
      );
    }
    logs.removeWhere((l) => ids.contains(l.id));
    _forget(ids.toList());
    logs.addAll(fresh);
    _statsDirty = true;
    _changed();
  }

  void _rebuildStats() {
    _stats.clear();
    for (final l in logs) {
      if (l.topicId == null) continue;
      final s = _stats.putIfAbsent(l.topicId!, TopicStats.new);
      s.minutes += l.minutes;
      s.questions += l.questions;
      s.correct += l.correct;
      s.wrong += l.wrong;
    }
    _statsDirty = false;
  }

  TopicStats statsOf(String topicId) {
    if (_statsDirty) _rebuildStats();
    return _stats[topicId] ?? TopicStats();
  }

  /// Konunun kazanım (öğrenme çıktısı) bazında kayıtları: kod → toplamlar. Kronometre kayıtlarından.
  Map<String, TopicStats> kazanimStats(String topicId) {
    final out = <String, TopicStats>{};
    for (final l in logs) {
      if (l.topicId != topicId || l.kazanim == null) continue;
      final st = out.putIfAbsent(l.kazanim!, TopicStats.new);
      st.minutes += l.minutes;
      st.questions += l.questions;
      st.correct += l.correct;
      st.wrong += l.wrong;
    }
    return out;
  }

  ({int minutes, int questions}) totalsBetween(DateTime from, DateTime to) {
    var m = 0, q = 0;
    for (final l in logs) {
      final d = dayOf(l.date);
      if (!d.isBefore(from) && !d.isAfter(to)) {
        m += l.minutes;
        q += l.questions;
      }
    }
    return (minutes: m, questions: q);
  }

  /// Bir günün çalışma kayıtları (yeniden eskiye).
  List<StudyLog> logsOn(DateTime day) {
    final list = [
      for (final l in logs)
        if (sameDay(l.date, day)) l,
    ];
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Görevin konularına o gün girilmiş kayıtların toplamı (görev bitmeden ilerleme).
  ({int minutes, int questions}) taskLogged(PlanTask t) {
    if (t.topicIds.isEmpty) return (minutes: 0, questions: 0);
    final ids = t.topicIds.toSet();
    var m = 0, q = 0;
    for (final l in logs) {
      if (l.topicId != null && ids.contains(l.topicId) && sameDay(l.date, t.date)) {
        m += l.minutes;
        q += l.questions;
      }
    }
    return (minutes: m, questions: q);
  }

  /// Arka arkaya çalışma yapılan gün sayısı (bugün veya dünden geriye).
  /// Program başlangıcı varsa ondan önceki günler sayılmaz.
  int get streak {
    final sd = settings.startDate;
    final days = <DateTime>{
      for (final l in logs) dayOf(l.date),
      for (final t in tasks)
        if (t.done) dayOf(t.date),
    };
    var d = today();
    if (!days.contains(d)) d = addDays(d, -1);
    var n = 0;
    while (days.contains(d) && (sd == null || !d.isBefore(dayOf(sd)))) {
      n++;
      d = addDays(d, -1);
    }
    return n;
  }

  // -------------------------------------------------------------------------
  // Plan / ajanda
  // -------------------------------------------------------------------------

  /// Tek seferlik: günlük görev yerine günlük saat hedefi. "Ajandaya koy" ile yığılan
  /// bitmemiş "Deneme eksiği" görevleri kalkar; ne çalışacağın Bugün'deki saat kartında önerilir.
  bool _migrateUi() {
    if (settings.uiVersion >= 3) return false;
    // 3: Koçla çalışıyorsun; ÇAKIR ajandaya görev atmaz. Bitmemiş otomatik ve "deneme eksiği" görevleri kalkar,
    // kendi eklediklerin kalır. Eksik konular yalnız hatırlatılır.
    settings.uiVersion = 3;
    settings.planMode = 0;
    final drop = [for (final t in tasks) if (!t.done && (t.auto || t.title.startsWith('Deneme eksiği:'))) t.id];
    tasks.removeWhere((t) => drop.contains(t.id));
    _forget(drop);
    return true;
  }

  /// Saat hedefi modu: ne çalışacağını sen seçersin; otomatik görevler gizlenir.
  bool get selfPlan => settings.planMode == 0;

  /// Bu modda görünen görev mi (saat hedefi modunda otomatik görevler gizli).
  bool taskVisible(PlanTask t) => !(selfPlan && t.auto);

  /// Programın kaçıncı günü (başlangıç günü 1). Başlangıç yoksa 0.
  int get programDay {
    final sd = settings.startDate;
    if (sd == null) return 0;
    final d = daysBetween(dayOf(sd), today());
    return d < 0 ? 0 : d + 1;
  }

  /// Geçmiş bir günden kalmış, yapılmamış görev mi. Program başlangıcından önceki görevler sayılmaz.
  bool isMissed(PlanTask t, [DateTime? day]) {
    final t0 = day ?? today();
    final sd = settings.startDate;
    return !t.done &&
        t.date.isBefore(t0) &&
        t.kind != TaskKind.exam &&
        taskVisible(t) &&
        (sd == null || !t.date.isBefore(dayOf(sd)));
  }

  /// "Her şeye bugün başla": çalışma kayıtları, konu seviyeleri, denemeler, okul notları,
  /// ödevler ve haftalık program kalır. Bitmemiş otomatik görevler ve geçmişten biriken
  /// görevler silinir; program bugünden başlar ve ÇAKIR her güne ne yapacağını dağıtır.
  /// Oluşturulan görev sayısını döner.
  int freshStart({bool program = false}) {
    final t0 = today();
    final drop = <String>{
      for (final t in tasks)
        if (!t.done && (t.auto || t.date.isBefore(t0))) t.id,
    };
    _forget(drop);
    tasks.removeWhere((t) => drop.contains(t.id));
    settings.startDate = t0;
    if (program) settings.planMode = 1;
    final created = settings.planMode == 1 ? Planner(this).build(t0, settings.planDays) : <PlanTask>[];
    tasks.addAll(created);
    _emit('fresh_start', {'removed': drop.length, 'created': created.length});
    _changed();
    return created.length;
  }

  List<PlanTask> tasksOn(DateTime day) {
    final list = [
      for (final t in tasks)
        if (sameDay(t.date, day) && taskVisible(t)) t,
    ];
    list.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      return a.kind.index.compareTo(b.kind.index);
    });
    return list;
  }

  void addTask(PlanTask t) {
    tasks.add(t);
    _changed();
  }

  void removeTask(String id) {
    tasks.removeWhere((t) => t.id == id);
    _forget([id]);
    _changed();
  }

  void updateTask(PlanTask t) => _changed();

  /// Görevi tamamlar; isteğe bağlı olarak çalışma kaydı ekler ve konuyu günceller.
  void completeTask(PlanTask t, {int minutes = 0, int questions = 0, int correct = 0, int wrong = 0, bool markTopicDone = false}) {
    t.done = true;
    if (minutes > 0 || questions > 0) {
      final perTopic = t.topicIds.isEmpty ? 1 : t.topicIds.length;
      if (t.topicIds.isEmpty) {
        logs.add(
          StudyLog(
            id: newId(),
            date: DateTime.now(),
            subjectId: t.subjectId,
            minutes: minutes,
            questions: questions,
            correct: correct,
            wrong: wrong,
          ),
        );
      } else {
        for (final id in t.topicIds) {
          logs.add(
            StudyLog(
              id: newId(),
              date: DateTime.now(),
              topicId: id,
              subjectId: t.subjectId,
              minutes: minutes ~/ perTopic,
              questions: questions ~/ perTopic,
              correct: correct ~/ perTopic,
              wrong: wrong ~/ perTopic,
            ),
          );
        }
      }
    }
    for (final id in t.topicIds) {
      if (t.kind == TaskKind.review) {
        _advanceReview(id);
      } else if (t.kind == TaskKind.study) {
        final p = progressOf(id);
        if (markTopicDone) {
          if (p.status != TopicStatus.done) {
            p.status = TopicStatus.done;
            p.doneAt = DateTime.now();
            p.reviewStage = 0;
            p.nextReview = addDays(today(), reviewIntervals.first);
          }
        } else if (p.status == TopicStatus.none) {
          p.status = TopicStatus.studying;
        }
      }
    }
    _emit('task_done', {
      'id': t.id,
      'title': t.title,
      'subject': t.subjectId,
      'minutes': minutes,
      'questions': questions,
      'correct': correct,
      'wrong': wrong,
      'planned': t.minutes,
      'tracked': t.spentSec ~/ 60,
    });
    _changed();
  }

  void uncompleteTask(PlanTask t) {
    t.done = false;
    _changed();
  }

  /// Bugünden itibaren otomatik planı yeniden üretir.
  int generatePlan() {
    final from = today();
    _forget([
      for (final t in tasks)
        if (t.auto && !t.done && !t.date.isBefore(from)) t.id,
    ]);
    tasks.removeWhere((t) => t.auto && !t.done && !t.date.isBefore(from));
    final created = Planner(this).build(from, settings.planDays);
    tasks.addAll(created);
    _changed();
    return created.length;
  }

  /// Geçmiş günlerde yapılmamış otomatik görevleri bugüne taşır.
  int carryOverMissed() {
    final t0 = today();
    var n = 0;
    for (final t in tasks) {
      if (isMissed(t, t0)) {
        t.date = t0;
        n++;
      }
    }
    if (n > 0) _changed();
    return n;
  }

  /// Biriken görevleri [plan] önizlemesindeki günlere taşır.
  int applySplit(List<(DateTime, List<PlanTask>)> plan) {
    var n = 0;
    for (final (day, list) in plan) {
      for (final t in list) {
        t.date = day;
        n++;
      }
    }
    if (n > 0) _changed();
    return n;
  }

  /// Deneme analizinin ajandaya dağıttığı, henüz yapılmamış eksik görevleri.
  bool isGapTask(PlanTask t) => !t.done && t.title.startsWith('Deneme eksiği:');

  /// Sıfırlanınca gidecekler (önizleme).
  ({int missed, int gaps, int reviews}) backlogResetPreview() {
    final t0 = today();
    var missed = 0, gaps = 0;
    for (final t in tasks) {
      if (t.done || t.kind == TaskKind.exam) continue;
      if (t.date.isBefore(t0)) {
        missed++;
      } else if (isGapTask(t)) {
        gaps++;
      }
    }
    return (missed: missed, gaps: gaps, reviews: dueReviews(addDays(t0, -1)).length);
  }

  /// "Biriktirdiklerimi sıfırla, bugünden başla": yapılmamış eski görevler ve denemelerden dağıtılan
  /// eksik görevleri silinir; zamanı geçmiş tekrarlar yarından itibaren günde 2'şer yayılır.
  /// Çalışma kayıtların, seviyelerin, denemelerin ve serin olduğu gibi kalır.
  ({int missed, int gaps, int reviews}) resetBacklog() {
    final t0 = today();
    var missed = 0, gaps = 0;
    final drop = <String>{};
    for (final t in tasks) {
      if (t.done || t.kind == TaskKind.exam) continue;
      if (t.date.isBefore(t0)) {
        drop.add(t.id);
        missed++;
      } else if (isGapTask(t)) {
        drop.add(t.id);
        gaps++;
      }
    }
    _forget(drop);
    tasks.removeWhere((t) => drop.contains(t.id));
    final late = dueReviews(addDays(t0, -1));
    for (var i = 0; i < late.length; i++) {
      progress[late[i].id]!.nextReview = addDays(t0, 1 + i ~/ 2);
    }
    _emit('backlog_reset', {'missed': missed, 'gaps': gaps, 'reviews': late.length});
    _changed();
    return (missed: missed, gaps: gaps, reviews: late.length);
  }

  int get missedCount {
    final t0 = today();
    return tasks.where((t) => isMissed(t, t0)).length;
  }

  // -------------------------------------------------------------------------
  // Saat hedefi: kendi seçtiğin çalışmalar
  // -------------------------------------------------------------------------

  /// Bir günün seçimleri (eklenme sırasıyla).
  List<StudyPick> picksOn(DateTime day) => [
    for (final x in picks)
      if (sameDay(x.date, day)) x,
  ];

  void addPick(StudyPick x) {
    x.date = dayOf(x.date);
    picks.add(x);
    _changed();
  }

  void updatePick(StudyPick x) => _changed();

  void removePick(String id) {
    picks.removeWhere((x) => x.id == id);
    _forget([id]);
    _changed();
  }

  void movePick(StudyPick x, DateTime day) {
    x.date = dayOf(day);
    x.runStart = null;
    _changed();
  }

  /// Kronometreyi başlatır (diğer çalışanları durdurmadan önce süreleri kaydedilir).
  void startPick(StudyPick x) {
    for (final o in picks) {
      if (o.running && o.id != x.id) stopPick(o, save: true, notify: false);
    }
    x.runStart = DateTime.now();
    _changed();
  }

  /// Kronometreyi durdurur; geçen dakikayı döner. [save]: süre kayda yazılır.
  int stopPick(StudyPick x, {bool save = false, bool notify = true}) {
    final st = x.runStart;
    x.runStart = null;
    final mins = st == null ? 0 : DateTime.now().difference(st).inMinutes;
    if (save && mins > 0) {
      logs.add(
        StudyLog(
          id: newId(),
          date: DateTime.now(),
          topicId: x.topicId,
          subjectId: x.subjectId ?? (x.topicId == null ? null : curriculum.topicById[x.topicId]?.unit.subject.id),
          minutes: mins,
        ),
      );
      if (x.topicId != null && statusOf(x.topicId!) == TopicStatus.none) progressOf(x.topicId!).status = TopicStatus.studying;
    }
    if (notify) _changed();
    return mins;
  }

  /// Tik: seçim yapıldı sayılır; ayrılan sürenin kayda geçmemiş kısmı kayıt olarak yazılır.
  /// Tik kaldırılırsa o kayıt silinir. [minutes]: süreyi elle ver (dikteyle "yaptım" denince).
  void setPickDone(StudyPick x, bool done, {int? minutes}) {
    if (x.running) stopPick(x, save: true, notify: false);
    if (done) {
      x.closed = true;
      final rest = minutes ?? x.minutes - pickStats(x.date).of(x).minutes;
      if (rest > 0 && x.logId == null) {
        final now = DateTime.now();
        final l = StudyLog(
          id: newId(),
          date: sameDay(x.date, now) ? now : DateTime(x.date.year, x.date.month, x.date.day, 20),
          topicId: x.topicId,
          subjectId: pickSubject(x)?.id,
          minutes: rest,
        );
        logs.add(l);
        x.logId = l.id;
        final t = x.topicId;
        if (t != null && statusOf(t) == TopicStatus.none) progressOf(t).status = TopicStatus.studying;
      }
    } else {
      x.closed = false;
      final id = x.logId;
      if (id != null) {
        logs.removeWhere((l) => l.id == id);
        _forget([id]);
        x.logId = null;
      }
    }
    _changed();
  }

  /// Söylenen/girilen çalışmaya uyan seçim: önce aynı konu, sonra aynı ders.
  StudyPick? pickFor(DateTime day, {String? topicId, String? subjectId}) {
    final list = picksOn(day).where((x) => !x.closed).toList();
    final sid = subjectId ?? (topicId == null ? null : curriculum.topicById[topicId]?.unit.subject.id);
    if (topicId != null) {
      for (final x in list) {
        if (x.topicId == topicId) return x;
      }
    }
    if (sid == null) return null;
    for (final x in list) {
      if (pickSubject(x)?.id == sid && (topicId == null || x.topicId == null)) return x;
    }
    for (final x in list) {
      if (_subjKey(pickSubject(x)?.id) == _subjKey(sid) && (topicId == null || x.topicId == null)) return x;
    }
    return null;
  }

  static String _subjKey(String? sid) => sid == null ? '' : sid.split('-').last;

  /// Günün kayıtlarını seçimlere dağıtır: önce aynı konu, sonra aynı ders, sonra serbest seçim.
  /// Hiçbirine uymayan kayıt "plan dışı" sayılır (yine de günün toplamına yazılır).
  DayPickStats pickStats(DateTime day) {
    final list = picksOn(day);
    final by = <String, PickDone>{for (final x in list) x.id: PickDone()};
    final extra = PickDone();
    for (final l in logsOn(day)) {
      final topic = l.topicId == null ? null : curriculum.topicById[l.topicId];
      final sid = topic?.unit.subject.id ?? l.subjectId;
      StudyPick? hit;
      for (final x in list) {
        if (x.topicId != null && x.topicId == l.topicId) {
          hit = x;
          break;
        }
      }
      if (hit == null) {
        for (final x in list) {
          if (x.topicId == null && x.subjectId != null && x.subjectId == sid) {
            hit = x;
            break;
          }
        }
      }
      if (hit == null && sid != null) {
        for (final x in list) {
          if (x.topicId == null && x.subjectId != null && _subjKey(x.subjectId) == _subjKey(sid)) {
            hit = x;
            break;
          }
        }
      }
      hit ??= list.where((x) => x.free).firstOrNull;
      (hit == null ? extra : by[hit.id]!).add(l);
    }
    final studied = logsOn(day).fold<int>(0, (a, l) => a + l.minutes);
    final planned = list.fold<int>(0, (a, x) => a + x.minutes);
    return DayPickStats(by, extra, studied, planned);
  }

  /// Çalışan kronometrelerin (henüz kayda geçmemiş) dakikası.
  int liveMinutes(DateTime day) => picksOn(day)
      .where((x) => x.running)
      .fold<int>(0, (a, x) => a + DateTime.now().difference(x.runStart!).inMinutes);

  /// Seçim bitti mi: ayrılan süre doldu ya da elle "tamam" dendi.
  bool pickDone(StudyPick x, [DayPickStats? st]) {
    if (x.closed) return true;
    final d = (st ?? pickStats(x.date)).of(x);
    return x.minutes > 0 && d.minutes >= x.minutes;
  }

  Subject? pickSubject(StudyPick x) {
    final t = x.topicId == null ? null : curriculum.topicById[x.topicId];
    return t?.unit.subject ?? (x.subjectId == null ? null : curriculum.subjectById[x.subjectId]);
  }

  /// Seçimin adı: konu, not ("Türev"), ders ya da "Serbest çalışma".
  String pickTitle(StudyPick x) {
    final t = x.topicId == null ? null : curriculum.topicById[x.topicId];
    if (t != null) return t.name;
    if (x.note.isNotEmpty) return x.note;
    return pickSubject(x)?.fullName ?? 'Serbest çalışma';
  }

  /// Başlık ders adı değilse altına yazılacak ders adı.
  String pickSubtitle(StudyPick x) {
    final sb = pickSubject(x);
    if (sb == null) return x.topicId == null && x.note.isEmpty ? 'Hangi ders olursa' : '';
    final title = pickTitle(x);
    return title == sb.fullName ? '' : sb.fullName;
  }

  /// Günün hedef üçlüsü (dakika).
  /// Güne özel çalışma hedefi (dk): "bugün 2,5 saat" — yoksa haftalık programdaki günlük hedef.
  final Map<String, int> dayTargets = {};

  static String _dk(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  int targetFor(DateTime day) => dayTargets[_dk(day)] ?? (settings.dailyMinutes <= 0 ? 240 : settings.dailyMinutes);

  bool hasDayTarget(DateTime day) => dayTargets.containsKey(_dk(day));

  /// Yalnızca o günün hedefi (null → haftalık hedefe dön).
  void setDayTarget(DateTime day, int? minutes) {
    final k = _dk(day);
    if (minutes == null) {
      dayTargets.remove(k);
    } else {
      dayTargets[k] = minutes.clamp(15, 16 * 60);
    }
    // Eski günleri tutma.
    final cut = _dk(addDays(today(), -14));
    dayTargets.removeWhere((key, _) => key.compareTo(cut) < 0);
    _changed();
  }

  /// Haftalık programdaki günlük hedef (her gün için).
  void setWeekTarget(int minutes) {
    settings.dailyMinutes = minutes.clamp(15, 16 * 60);
    for (final w in weekPlans) {
      if (!today().isBefore(w.start) && today().isBefore(addDays(w.start, 7))) w.dailyMinutes = settings.dailyMinutes;
    }
    _changed();
  }

  ({int min, int target, int max}) get hourTargets {
    final st = settings;
    final target = targetFor(today());
    final mn = st.minMinutes.clamp(0, target);
    final mx = st.maxMinutes < target ? target : st.maxMinutes;
    return (min: mn, target: target, max: mx);
  }

  // -------------------------------------------------------------------------
  // Denemeler
  // -------------------------------------------------------------------------

  /// Denemeler ekranında açık sekme (TYT/AYT); kaydedilmez.
  String examTab = '';

  void saveMockExam(MockExam m) {
    examTab = m.kind;
    final isNew = !mockExams.any((x) => x.id == m.id);
    if (isNew) {
      _emit('exam', {
        'title': '${m.kind} • ${m.name}',
        'questions': m.correct + m.wrong,
        'correct': m.correct,
        'wrong': m.wrong,
        'net': m.net,
        'kind': m.kind,
      });
    }
    final old = mockExams.where((x) => x.id == m.id).firstOrNull;
    m.addedAt ??= old?.addedAt ?? (isNew ? DateTime.now() : null);
    if (!isNew) m.editedAt = DateTime.now();
    m.pdfUrl = m.pdfUrl.isEmpty ? old?.pdfUrl ?? '' : m.pdfUrl;
    m.videoUrl = m.videoUrl.isEmpty ? old?.videoUrl ?? '' : m.videoUrl;
    m.fileName ??= old?.fileName;
    m.fileKey ??= old?.fileKey;
    // Düzenleyici alt testleri bilmez: bölümün sonucu değişmediyse eski alt testler kalır.
    if (m.sub.isEmpty && old != null && old.sub.isNotEmpty && old.kind == m.kind) {
      for (final e in (sectionSubjects[m.kind] ?? const <String, List<String>>{}).entries) {
        final a = old.scores[e.key], b = m.scores[e.key];
        if (a == null || b == null || a.correct != b.correct || a.wrong != b.wrong || a.total != b.total) continue;
        for (final id in e.value) {
          if (old.sub[id] != null) m.sub[id] = old.sub[id]!;
        }
      }
    }
    mockExams.removeWhere((x) => x.id == m.id);
    mockExams.add(m);
    mockExams.sort((a, b) => a.date.compareTo(b.date));
    _changed();
  }

  /// Silinen denemeyi geri getirir ("Geri al").
  void restoreMockExam(MockExam m) {
    mockExams.add(m);
    mockExams.sort((a, b) => a.date.compareTo(b.date));
    _changed();
  }

  /// Sınavın dosyası / bağlantıları değişti.
  void updateMockExam(MockExam m) => _changed();

  void removeMockExam(String id) {
    mockExams.removeWhere((m) => m.id == id);
    _forget([id]);
    _changed();
  }

  List<MockExam> examsOf(String kind) => [
    for (final m in mockExams)
      if (m.kind == kind) m,
  ];

  // -------------------------------------------------------------------------
  // Haftalık program, ödevler, soru kaydı
  // -------------------------------------------------------------------------

  List<RoutineBlock> blocksOn(int weekday) => [
    for (final b in routine)
      if (b.weekday == weekday) b,
  ]..sort((a, b) => a.start.compareTo(b.start));

  void saveBlock(RoutineBlock b) {
    if (!routine.contains(b)) routine.add(b);
    _changed();
  }

  void removeBlock(RoutineBlock b) {
    routine.remove(b);
    _changed();
  }

  void replaceRoutine(List<RoutineBlock> blocks) {
    routine
      ..clear()
      ..addAll(blocks);
    _changed();
  }

  void saveHomework(Homework h) {
    homework.removeWhere((x) => x.id == h.id);
    homework.add(h);
    homework.sort((a, b) => a.due.compareTo(b.due));
    _changed();
  }

  void removeHomework(String id) {
    homework.removeWhere((x) => x.id == id);
    _forget([id]);
    _changed();
  }

  /// Ödevi bitirir; çözülen soruları haftalık sayaca yazar.
  void completeHomework(Homework h, {int questions = 0, int correct = 0, int wrong = 0}) {
    h.done = true;
    if (questions > 0) {
      logs.add(
        StudyLog(
          id: newId(),
          date: DateTime.now(),
          subjectId: h.subjectId,
          minutes: h.minutes,
          questions: questions,
          correct: correct,
          wrong: wrong,
        ),
      );
    }
    _emit('homework_done', {
      'id': h.id,
      'title': h.title,
      'subject': h.subjectId,
      'minutes': h.minutes,
      'questions': questions,
      'correct': correct,
      'wrong': wrong,
    });
    _changed();
  }

  /// Serbest soru kaydı (dershanenin haftalık listesi için).
  void logQuestions({String? subjectId, required int questions, int correct = 0, int wrong = 0, int minutes = 0, DateTime? date}) {
    logs.add(
      StudyLog(
        id: newId(),
        date: date ?? DateTime.now(),
        subjectId: subjectId,
        questions: questions,
        correct: correct,
        wrong: wrong,
        minutes: minutes,
      ),
    );
    _emit('questions', {
      'title': 'Soru kaydı',
      'subject': subjectId,
      'minutes': minutes,
      'questions': questions,
      'correct': correct,
      'wrong': wrong,
    });
    _changed();
  }

  // -------------------------------------------------------------------------
  // Ayarlar
  // -------------------------------------------------------------------------

  void updateSettings(void Function(Settings s) fn) {
    fn(settings);
    _changed();
  }
}

/// Bir seçime düşen kayıtların toplamı.
class PickDone {
  int minutes = 0, questions = 0, correct = 0, wrong = 0, count = 0;

  void add(StudyLog l) {
    minutes += l.minutes;
    questions += l.questions;
    correct += l.correct;
    wrong += l.wrong;
    count++;
  }
}

class DayPickStats {
  DayPickStats(this.byPick, this.unplanned, this.studied, this.planned);
  final Map<String, PickDone> byPick;

  /// Hiçbir seçime uymayan kayıtlar.
  final PickDone unplanned;

  /// Günün toplam çalışma süresi (tüm kayıtlar).
  final int studied;

  /// Seçimlere ayrılan toplam süre.
  final int planned;

  PickDone of(StudyPick x) => byPick[x.id] ?? PickDone();
}

/// Konunun denemelerden yediği düşüş.
class ExamHit {
  const ExamHit(this.penalty, this.missed, this.exams, this.byExam);

  /// Yüzdeden düşülen pay (0–0,7).
  final double penalty;

  /// Denemelerde toplam kaçan soru ve kaç denemede kaçtığı.
  final int missed, exams;

  /// Deneme id → o denemenin payı (çalıştıkça azalır).
  final Map<String, double> byExam;
}
