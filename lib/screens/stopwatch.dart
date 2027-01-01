import '../widgets/session_xp.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../fx/speech.dart';
import '../voice_fill.dart';
import '../place.dart';
import '../widgets/place_chips.dart';
import '../dictation.dart' show matchStudyText;
import 'focus_clock.dart' show openFocusClock, fmtSec, LapStrip;
import '../projections.dart' show subjectsOn;
import '../sw_split.dart';
import 'log_edit.dart' show editLaterAction;

String fmtClockSec(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

/// Saniyede bir yenilenen saat metni.
class _Ticker extends StatefulWidget {
  const _Ticker({required this.builder});
  final Widget Function(BuildContext context, int seconds) builder;

  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  Timer? t;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && AppScope.read(context).swRunning) setState(() {});
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, AppScope.of(context).swSeconds);
}

/// Tablet sol menüsü: kronometre.
class StopwatchNav extends StatelessWidget {
  const StopwatchNav({super.key, required this.extended});
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final c = s.swRunning ? p.success : (s.swActive ? const Color(0xFFF59E0B) : p.muted);
    if (!extended) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showStopwatchSheet(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [
              Icon(Icons.timer_rounded, color: c),
              _Ticker(builder: (_, sec) => Text(s.swActive ? fmtClockSec(sec) : 'Kronometre', style: TextStyle(fontSize: 10.5, color: c, fontWeight: FontWeight.w800))),
            ]),
          ),
        ),
      );
    }
    return const Padding(padding: EdgeInsets.fromLTRB(10, 0, 10, 12), child: _SideStopwatch());
  }
}

/// Tablet sol menüsündeki canlı kronometre kartı: durum, büyük saat, bu bölüm, günlük hedef çubuğu,
/// tek dokunuşla başlat/duraklat, bölüm ayır, bitir; süre ayarı.
class _SideStopwatch extends StatelessWidget {
  const _SideStopwatch();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    const amber = Color(0xFFF59E0B);
    final run = s.swRunning, active = s.swActive;
    final c = run ? p.success : (active ? amber : p.accent);
    final logged = s.totalsBetween(today(), today()).minutes;
    final target = s.settings.dailyMinutes <= 0 ? 240 : s.settings.dailyMinutes;
    return _Ticker(builder: (_, sec) {
      final lapStart = s.swLaps.isEmpty ? 0 : s.swLaps.last;
      final seg = sec - lapStart;
      final dayMin = logged + s.swSecondsOn(today()) ~/ 60;
      final frac = (dayMin / target).clamp(0.0, 1.0);
      final blink = run && sec.isEven;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.withValues(alpha: run ? .26 : .16), c.withValues(alpha: .05)],
          ),
          border: Border.all(color: c.withValues(alpha: run ? .65 : .35), width: run ? 1.4 : 1),
          boxShadow: run ? [BoxShadow(color: c.withValues(alpha: .25), blurRadius: 18, spreadRadius: -4)] : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Durum satırı
          Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: run ? (blink ? c : c.withValues(alpha: .3)) : c),
            ),
            const SizedBox(width: 6),
            Text(run ? 'ÇALIŞIYORSUN' : (active ? 'DURAKLATILDI' : 'KRONOMETRE'),
                style: TextStyle(color: c, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => openFocusClock(context),
              child: Padding(padding: const EdgeInsets.all(2), child: Icon(Icons.open_in_full_rounded, size: 15, color: p.muted)),
            ),
          ]),
          const SizedBox(height: 6),
          // Büyük saat
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              fmtClockSec(sec),
              style: TextStyle(fontSize: 34, height: 1.05, fontWeight: FontWeight.w900, color: active ? p.text : p.faint, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          // Bu bölüm + önceki bölümler
          SizedBox(
            height: 18,
            child: active
                ? Text(
                    s.swLaps.isEmpty
                        ? 'Bayrakla bölüm ayırabilirsin'
                        : '${s.swLaps.length + 1}. bölüm ${fmtClockSec(seg)} • ${[for (var i = 0; i < s.swLaps.length; i++) ((s.swLaps[i] - (i == 0 ? 0 : s.swLaps[i - 1])) / 60).round()].join(' + ')} dk',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                  )
                : Text('Çalışmaya başlarken bas', style: TextStyle(color: p.muted, fontSize: 11.5)),
          ),
          if (active) const SwSinceLine(),
          if (active) const Padding(padding: EdgeInsets.only(top: 8), child: SessionXp(compact: true)),
          const SizedBox(height: 10),
          // Günlük hedef
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: frac, minHeight: 5, color: c, backgroundColor: p.text.withValues(alpha: .08)),
          ),
          const SizedBox(height: 4),
          Text('Bugün ${fmtMinutes(dayMin)} / ${fmtMinutes(target)}', style: TextStyle(color: p.muted, fontSize: 10.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          // Ana düğmeler
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: run ? amber : p.success,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  s.swToggle();
                },
                icon: Icon(run ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 20),
                label: Text(run ? 'Duraklat' : (active ? 'Devam' : 'Başlat'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            if (active) ...[
              const SizedBox(width: 6),
              _RoundBtn(icon: Icons.flag_rounded, tip: 'Bölüm ayır', color: p.text, onTap: s.swLap),
              const SizedBox(width: 6),
              _RoundBtn(icon: Icons.check_rounded, tip: 'Bitir ve kaydet', color: p.danger, onTap: () => showStopwatchSave(context)),
            ],
          ]),
          if (active) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.text.withValues(alpha: .12))),
              child: Row(children: [
                for (final d in [-5, -1, 1, 5]) ...[
                  if (d == 1) Container(width: 1, height: 18, color: p.text.withValues(alpha: .12)),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => s.swAdjust(d * 60),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('${d > 0 ? '+' : '−'}${d.abs()}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('dakika ileri / geri', textAlign: TextAlign.center, style: TextStyle(color: p.faint, fontSize: 9.5)),
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                    onPressed: () => s.swReset(undoable: true),
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                    label: const Text('Sıfırla', style: TextStyle(fontSize: 12)),
                  ),
                ),
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                    onPressed: s.swCanUndo ? s.swUndo : null,
                    icon: const Icon(Icons.undo_rounded, size: 16),
                    label: const Text('Geri al', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
          if (!active && s.swCanUndo) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: s.swUndo,
              icon: const Icon(Icons.undo_rounded, size: 16),
              label: const Text('Sıfırlamayı geri al', style: TextStyle(fontSize: 12)),
            ),
          ],
        ]),
      );
    });
  }
}

/// Oturum dün (ya da daha önce) başladıysa: "Dün 21:05'ten beri • kaydederken günlere bölünür".
class SwSinceLine extends StatelessWidget {
  const SwSinceLine({super.key, this.center = false, this.color});
  final bool center;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final b = s.swBegan;
    if (b == null || !dayOf(b).isBefore(today())) return const SizedBox.shrink();
    final todaySec = s.swSecondsOn(today());
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        'Başlangıç ${dayWord(b)} ${fmtHm(b.hour * 60 + b.minute)} • bugüne ${fmtMinutes(todaySec ~/ 60)} düşüyor, kaydederken günlere bölünür',
        textAlign: center ? TextAlign.center : TextAlign.start,
        style: TextStyle(color: color ?? const Color(0xFFF59E0B), fontSize: 11, fontWeight: FontWeight.w700, height: 1.3),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.tip, required this.color, required this.onTap});
  final IconData icon;
  final String tip;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Material(
          color: color.withValues(alpha: .12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: color.withValues(alpha: .35))),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: SizedBox(width: 42, height: 40, child: Icon(icon, size: 20, color: color)),
          ),
        ),
      );
}

class _Controls extends StatelessWidget {
  const _Controls();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    const size = 28.0;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        tooltip: s.swRunning ? 'Duraklat' : 'Başlat',
        onPressed: () {
          HapticFeedback.mediumImpact();
          s.swToggle();
        },
        icon: Icon(s.swRunning ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: size + 6, color: p.accent),
      ),
      IconButton(
        tooltip: 'Geri al',
        onPressed: s.swCanUndo ? s.swUndo : null,
        icon: Icon(Icons.undo_rounded, size: size),
      ),
      IconButton(
        tooltip: 'Sıfırla',
        onPressed: s.swActive ? () => s.swReset(undoable: true) : null,
        icon: Icon(Icons.restart_alt_rounded, size: size),
      ),
      IconButton(
        tooltip: 'Bölüm ayır',
        onPressed: s.swActive ? s.swLap : null,
        icon: Icon(Icons.flag_rounded, size: size),
      ),
      IconButton(
        tooltip: 'Bitir ve kaydet',
        onPressed: s.swActive ? () => showStopwatchSave(context) : null,
        icon: Icon(Icons.stop_circle_rounded, size: size, color: s.swActive ? p.danger : null),
      ),
    ]);
  }
}

/// Telefon / küçük menü: kronometre penceresi. Telefon yan çevrilmişse iki sütun: solda saat, sağda düğmeler.
Future<void> showStopwatchSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => AppScope(
        state: AppScope.read(context),
        child: Builder(builder: (c) {
          final s = AppScope.of(c);
          final p = Palette.of(c);
          final size = MediaQuery.sizeOf(c);
          final wide = size.width > size.height && size.height < 600;
          const title = Text('Kronometre', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16));
          final clock = _Ticker(
            builder: (_, sec) => Text(fmtClockSec(sec),
                style: TextStyle(fontSize: wide ? 48 : 52, fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
          );
          const since = Padding(padding: EdgeInsets.only(bottom: 6), child: SwSinceLine(center: true));
          final laps = Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: wide ? 120 : 160),
              child: SingleChildScrollView(child: LapStrip(state: s, dark: false)),
            ),
          );
          final adjust = Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
            for (final d in [-5, -1, 1, 5])
              ActionChip(label: Text('${d > 0 ? '+' : ''}$d dk'), onPressed: () => s.swAdjust(d * 60)),
          ]);
          final full = TextButton.icon(
            onPressed: () {
              Navigator.pop(c);
              openFocusClock(context);
            },
            icon: const Icon(Icons.fullscreen_rounded),
            label: const Text('Ekran saatini aç (tam ekran)'),
          );
          final hint = Text('Bayrak: bölüm ayır (ör. video bitti, soruya geçtim). Kırmızı: bitir ve kaydet.',
              textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12));
          if (wide) {
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      title,
                      const SizedBox(height: 4),
                      clock,
                      if (s.swActive) since,
                      if (s.swActive) const Padding(padding: EdgeInsets.only(bottom: 8), child: SessionXp()),
                      adjust,
                    ]),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (s.swActive) laps,
                      const _Controls(),
                      full,
                      hint,
                    ]),
                  ),
                ]),
              ),
            );
          }
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                title,
                const SizedBox(height: 8),
                clock,
                if (s.swActive) since,
                if (s.swActive) const Padding(padding: EdgeInsets.only(bottom: 10), child: SessionXp()),
                if (s.swActive) laps,
                adjust,
                const _Controls(),
                full,
                hint,
              ]),
            ),
          );
        }),
      ),
    );

const swKinds = [
  ('video', 'Konu videosu izledim', Icons.smart_display_rounded),
  ('vsoru', 'Konu videosu üzerinden soru çözdüm', Icons.ondemand_video_rounded),
  ('kitap', 'Kendi test kitabımdan (PDF\'ten) soru çözdüm', Icons.menu_book_rounded),
  ('', 'Diğer', Icons.more_horiz_rounded),
];
const moods = ['😫', '😕', '😐', '🙂', '🔥'];
const moodNames = ['Çok kötü', 'Kötü', 'Normal', 'İyi', 'Harika'];
const ratings = ['Boşa geçti', 'İdare eder', 'İyi', 'Çok verimli'];

class _Seg {
  _Seg(this.minutes, this.kind, {String name = '', this.range = ''})
      : min = TextEditingController(text: '$minutes'),
        name = TextEditingController(text: name);
  int minutes;
  String kind;
  final TextEditingController min;

  /// Bölümün adı ("Paragraf", "Newton") ve ondan bulunan konu; yoksa üstteki konu geçerli.
  final TextEditingController name;
  Topic? topic;
  final String range;
  final q = TextEditingController(), c = TextEditingController(), w = TextEditingController();
  int n(TextEditingController x) => int.tryParse(x.text.trim()) ?? 0;
  bool get solves => kind != 'video';
  int get blank => (n(q) - n(c) - n(w)).clamp(0, 9999);
  String? get error => !solves ? null : (n(c) + n(w) > n(q) && n(q) > 0 ? 'Doğru + yanlış, soru sayısını geçemez' : (n(q) == 0 && (n(c) > 0 || n(w) > 0) ? 'Soru sayısını yaz' : null));
  void setMin(int m) {
    minutes = m.clamp(1, 900);
    min.text = '$minutes';
  }
}

/// Bölüm sınırlarından dakikalar: yuvarlama birikimli yapılır, toplam ölçülen süreye eşit kalır.
List<int> segmentMinutes(List<int> laps, int totalSec) {
  final bounds = [...laps, totalSec];
  final out = <int>[];
  var prevMin = 0;
  for (final b in bounds) {
    final cum = (b / 60).round();
    out.add(cum - prevMin);
    prevMin = cum;
  }
  // 1 dakikadan kısa bölüm olmasın; fark sondaki en uzun bölümden alınır.
  for (var i = 0; i < out.length; i++) {
    if (out[i] < 1) {
      final need = 1 - out[i];
      out[i] = 1;
      var j = out.length - 1;
      for (var k = 0; k < out.length; k++) {
        if (out[k] > out[j]) j = k;
      }
      if (out[j] - need >= 1 && j != i) out[j] -= need;
    }
  }
  return out;
}

/// [subjectId]: ekran saatinde "şu an" seçtiğin ders (paragraf → TYT Türkçe, geometri → TYT Matematik).
Future<void> showStopwatchSave(BuildContext context, {String? subjectId}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppScope(state: AppScope.read(context), child: _SaveSheet(subjectId: subjectId)),
    );

class _SaveSheet extends StatefulWidget {
  const _SaveSheet({this.subjectId});
  final String? subjectId;

  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  late AppState s;
  final segs = <_Seg>[];
  final note = TextEditingController();
  String? exam;
  Subject? subject;
  Topic? topic;
  String? kazanim;
  int? mood, rating;
  String place = guessPlace(DateTime.now());
  int measured = 0;
  bool listening = false;
  String heard = '', voiceInfo = '';
  bool tried = false;

  /// Ne zaman çalışıldı: kronometrenin duvar saati aralıkları, kullanıcının kaydırması, gün seçimi.
  late List<(DateTime, DateTime)> runs0;
  Duration shift = Duration.zero;
  SwDayMode dayMode = SwDayMode.split;
  List<(DateTime, DateTime)> get runs => [for (final r in runs0) (r.$1.add(shift), r.$2.add(shift))];
  DateTime get began => runs.first.$1;
  DateTime get ended => runs.last.$2;
  bool get crosses => crossesMidnight(runs);
  List<SwPiece> get pieces => splitSession(runs, [for (final x in segs) x.minutes], mode: dayMode);

  static const _whole = '__whole__';

  @override
  void initState() {
    super.initState();
    s = AppScope.read(context);
    if (s.swRunning) s.swToggle();
    measured = (s.swSeconds / 60).round().clamp(1, 1 << 20);
    // ±dk düzeltmeleri saate de yansısın (15 dk'lık oturum "21:53–21:53" görünmesin).
    runs0 = fitRuns(s.swIntervals, s.swSeconds);
    final pre = widget.subjectId == null ? null : s.curriculum.subjectById[widget.subjectId];
    if (pre != null) {
      exam = pre.id.startsWith('tyt') ? 'tyt' : 'ayt';
      subject = pre;
    }
    final mins = segmentMinutes(s.swLaps, s.swSeconds);
    final bounds = s.swSegments;
    for (var i = 0; i < mins.length; i++) {
      final nm = s.swNames[i] ?? '';
      final qq = s.swQs[i];
      final kind = nm.isNotEmpty
          ? (fold(nm).contains('video') ? 'video' : 'kitap')
          : (mins.length > 1 && i == 0 && qq == null ? 'video' : 'kitap');
      final x = _Seg(mins[i], kind, name: nm, range: i < bounds.length ? '${fmtSec(bounds[i].$1)}–${fmtSec(bounds[i].$2)}' : '');
      if (qq != null) x.q.text = '$qq';
      x.topic = _topicOf(nm);
      segs.add(x);
    }
  }

  @override
  void dispose() {
    speechStop();
    note.dispose();
    super.dispose();
  }

  int get total => segs.fold(0, (a, x) => a + x.minutes);

  /// Bölüm adından konu: "Paragraf" → paragraf, "Newton" → Newton'un Hareket Yasaları.
  Topic? _topicOf(String name) {
    final f = fold(name);
    if (f.trim().isEmpty) return null;
    final m = matchStudyText(s, name, exam: f.contains('paragraf') || subject?.id.startsWith('tyt') == true ? 'tyt' : null).topic;
    if (f.contains('paragraf')) {
      // "Paragraf" tek başına: ana düşünce; "paragraf cümlede anlam" gibi ise o konu.
      if (m != null && m.unit.subject.id == 'tyt-tur' && fold(name).trim() != 'paragraf') return m;
      return s.curriculum.topicById['tyt-tur-0-paragrafta-ana-dusunce-ve-konu'];
    }
    return m;
  }

  /// Üstteki konu yalnız konusu bulunamayan bölüm varsa gerekir.
  bool get needMain => segs.any((x) => x.topic == null);

  List<Kazanim> get outcomes => topic == null ? const <Kazanim>[] : [...topic!.outcomes, if (topic!.outcomes.isEmpty) ...topic!.unit.outcomes];

  String? get missing {
    if (needMain) {
      if (exam == null) return 'Önce TYT mi AYT mi seç.';
      if (subject == null) return 'Dersi seç.';
      if (topic == null) return 'Konuyu seç.';
      if (outcomes.isNotEmpty && kazanim == null) return 'Kazanımı (öğrenme çıktısı) seç.';
    }
    for (final x in segs) {
      if (x.error != null) return '${segs.indexOf(x) + 1}. bölüm: ${x.error}';
    }
    if (mood == null) return '"Şu an kendini nasıl hissediyorsun?" sorusunu seç.';
    if (rating == null) return '"Bu süreyi iyi değerlendirdin mi?" sorusunu seç.';
    return null;
  }

  void _save() {
    setState(() => tried = true);
    final m = missing;
    if (m != null) {
      toast(context, m);
      return;
    }
    var q = 0;
    // Her bölüm gerçek saatine göre güne yazılır; gece yarısını geçen bölüm seçime göre bölünür.
    final pcs = pieces;
    final per = minutesPerDay(pcs);
    final created = <StudyLog>[];
    for (final pc in pcs) {
      final x = segs[pc.seg];
      final qq = x.solves && pc.main ? x.n(x.q) : 0;
      q += qq;
      final t = x.topic ?? topic!;
      final own = x.topic != null && x.topic != topic;
      final nm = x.name.text.trim();
      final log = StudyLog(
        id: newId(),
        date: pc.end,
        topicId: t.id,
        subjectId: t.unit.subject.id,
        minutes: pc.minutes,
        questions: qq,
        correct: x.solves && pc.main ? x.n(x.c) : 0,
        wrong: x.solves && pc.main ? x.n(x.w) : 0,
        kind: x.kind,
        kazanim: own || kazanim == _whole ? null : kazanim,
        mood: mood,
        rating: rating,
        note: [if (nm.isNotEmpty && segs.length > 1) nm, if (note.text.trim().isNotEmpty) note.text.trim()].join(' • '),
        place: place,
      );
      created.add(log);
      s.addLog(log);
      if (s.statusOf(t.id) == TopicStatus.none) s.setStatus(t.id, TopicStatus.studying);
    }
    s.swReset();
    final edit = editLaterAction(context, created);
    Navigator.pop(context);
    final nSub = subjectsOn(s, today()).length;
    toast(
      context,
      nSub > s.settings.maxSubjects
          ? 'Kaydedildi • Dikkat: bugün $nSub farklı ders oldu, kuralın en fazla ${s.settings.maxSubjects}'
          : per.length > 1
              ? 'Kaydedildi: ${per.map((x) => '${dayWord(x.$1)} ${fmtMinutes(x.$2)}').join(' + ')}${q > 0 ? ' • $q soru' : ''}'
              : 'Kaydedildi: ${fmtMinutes(total)}${q > 0 ? ' • $q soru' : ''} • ${per.isNotEmpty && !sameDay(per.first.$1, today()) ? '${dayWord(per.first.$1)} gününe' : 'Bugün, ajanda, konu ve haftalık hedefe'} işlendi',
      action: 'Düzenle',
      onAction: edit,
    );
  }

  static const _dative = ['Pazartesi\'ye', 'Salı\'ya', 'Çarşamba\'ya', 'Perşembe\'ye', 'Cuma\'ya', 'Cumartesi\'ye', 'Pazar\'a'];

  Widget _whenBox(Palette p) {
    final b = began, e = ended;
    final eDay = dayOf(e.subtract(const Duration(milliseconds: 1)));
    final cross = crosses;
    final per = minutesPerDay(pieces);
    const amber = Color(0xFFF59E0B);
    final c = cross ? amber : p.info;
    String hm(DateTime d) => fmtHm(d.hour * 60 + d.minute);
    final span = sameDay(b, eDay) ? '${dayWord(b)} • ${hm(b)}–${hm(e)}' : '${dayWord(b)} ${hm(b)} → ${dayWord(eDay)} ${hm(e)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: .35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(cross ? Icons.nights_stay_rounded : Icons.schedule_rounded, size: 18, color: c),
          const SizedBox(width: 8),
          Expanded(child: Text(span, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
          TextButton.icon(
            onPressed: _changeStart,
            icon: const Icon(Icons.edit_calendar_rounded, size: 16),
            label: const Text('Günü / saati değiştir', style: TextStyle(fontSize: 12.5)),
          ),
        ]),
        if (cross) ...[
          const SizedBox(height: 2),
          Text('Gece yarısını geçti. Hangi güne yazılsın?', style: TextStyle(fontSize: 12.5, color: p.text, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (m, t) in [
              (SwDayMode.split, 'Gece yarısından böl'),
              (SwDayMode.start, 'Hepsi ${_dative[b.weekday - 1]}'),
              (SwDayMode.end, 'Hepsi ${_dative[eDay.weekday - 1]}'),
            ])
              ChoiceChip(
                label: Text(t, style: const TextStyle(fontSize: 12.5)),
                selected: dayMode == m,
                onSelected: (_) => setState(() => dayMode = m),
              ),
          ]),
        ],
        const SizedBox(height: 6),
        Text(
          [
            per.map((x) => '${dayWord(x.$1)}: ${fmtMinutes(x.$2)}').join(' • '),
            if (cross && dayMode == SwDayMode.split) 'Her gün kendi saatlerini alır. Soru sayıları bölümün çoğunun geçtiği güne yazılır.',
            if (cross && dayMode == SwDayMode.start) 'Gece yarısından sonraki kısım 23:59\'da biter gibi yazılır.',
            if (cross && dayMode == SwDayMode.end) 'Gece yarısından önceki kısım 00:00\'da biter gibi yazılır.',
          ].join('\n'),
          style: TextStyle(fontSize: 12, color: p.muted, height: 1.35),
        ),
      ]),
    );
  }

  /// Başlangıç gününü ve saatini değiştir: oturum (aradaki molalarla birlikte) oraya kayar.
  Future<void> _changeStart() async {
    final b = began;
    final d = await showDatePicker(
      context: context,
      initialDate: dayOf(b).isAfter(today()) ? today() : dayOf(b),
      firstDate: addDays(today(), -60),
      lastDate: today(),
      helpText: 'Hangi gün başladın?',
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: b.hour, minute: b.minute),
      helpText: 'Saat kaçta başladın?',
    );
    if (t == null || !mounted) return;
    var delta = DateTime(d.year, d.month, d.day, t.hour, t.minute).difference(runs0.first.$1);
    final now = DateTime.now();
    final end = runs0.last.$2.add(delta);
    if (end.isAfter(now)) {
      delta -= end.difference(now);
      toast(context, 'Bitiş şu andan sonra olamaz: başlangıç ${fmtHm(runs0.first.$1.add(delta).hour * 60 + runs0.first.$1.add(delta).minute)} yapıldı.');
    }
    setState(() => shift = delta);
  }

  void _pickTopic(Topic t) {
    exam = t.unit.subject.id.startsWith('tyt') ? 'tyt' : 'ayt';
    subject = t.unit.subject;
    topic = t;
    kazanim = null;
  }

  void _applyVoice(String text) {
    final v = parseVoiceFill(text, s);
    setState(() {
      heard = text;
      if (v.topicId != null && s.curriculum.topicById[v.topicId] != null) {
        _pickTopic(s.curriculum.topicById[v.topicId]!);
      } else if (v.subjectId != null && s.curriculum.subjectById[v.subjectId] != null) {
        final sb = s.curriculum.subjectById[v.subjectId]!;
        exam = sb.id.startsWith('tyt') ? 'tyt' : 'ayt';
        subject = sb;
        topic = null;
        kazanim = null;
      }
      final seg = segs.last;
      if (v.kind != null) seg.kind = v.kind!;
      if (v.minutes != null && segs.length == 1) seg.setMin(v.minutes!);
      if (v.questions != null) seg.q.text = '${v.questions}';
      if (v.correct != null) seg.c.text = '${v.correct}';
      if (v.wrong != null) seg.w.text = '${v.wrong}';
      if (v.mood != null) mood = v.mood;
      if (v.rating != null) rating = v.rating;
      if (v.place != null) place = v.place!;
      note.text = text.trim();
      final f = v.filled(s);
      voiceInfo = f.isEmpty ? 'Söylediğini not alanına yazdım; alanları tanıyamadım, elle seç.' : 'Doldurdum: ${f.join(', ')}. Kontrol et.';
    });
  }

  void _toggleMic() {
    if (!speechSupported()) {
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Bu tarayıcıda sesle yazma yok'),
          content: const Text(
              'Bu tarayıcı konuşmayı yazıya çeviremiyor (iPhone/iPad Safari\'de çoğu zaman kapalıdır). Chrome kullanabilir ya da aşağıdaki not alanına dokunup klavyedeki 🎤 tuşuyla söyleyebilirsin; söylediğin yazılınca "Nottan doldur"a bas.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))],
        ),
      );
      return;
    }
    if (listening) {
      speechStop();
      setState(() => listening = false);
      return;
    }
    final ok = speechStart((text) {
      if (mounted) _applyVoice(text);
    }, (err) {
      if (!mounted) return;
      setState(() {
        listening = false;
        if (err.isNotEmpty && err != 'no-speech' && err != 'aborted') voiceInfo = 'Mikrofon açılamadı ($err). Not alanına klavyenin 🎤 tuşuyla söyleyebilirsin.';
      });
    });
    setState(() {
      listening = ok;
      voiceInfo = ok ? 'Dinliyorum… Örn: "AYT fizik çembersel hareket, 40 dakika video, sonra kitaptan 20 soru 15 doğru 3 yanlış, yorgunum ama verimliydi"' : 'Mikrofon açılamadı.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final exams = [for (final e in s.curriculum.exams) if (!(s.settings.field == 'DİL' && e.id == 'ayt')) e];
    final et = exams.where((e) => e.id == exam).firstOrNull;
    final subjects = et == null ? const <Subject>[] : s.visibleSubjects(et);
    final kz = outcomes;
    Widget label(String t, {bool need = false, bool ok = true}) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
          child: Row(children: [
            Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            if (need) Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 18, color: ok ? p.success : (tried ? p.danger : p.faint)),
          ]),
        );
    Widget numField(TextEditingController c, String hint) => SizedBox(
          width: 90,
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: hint, isDense: true),
          ),
        );
    Widget step(int n, String t, bool enabled) => Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text('$n. $t', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: enabled ? p.text : p.faint)),
        );
    final diff = total - measured;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.94,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
          child: Row(children: [
            Expanded(child: Text('Çalışmayı kaydet • ${fmtMinutes(total)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
            FilledButton.tonalIcon(
              onPressed: _toggleMic,
              icon: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded, size: 18),
              label: Text(listening ? 'Dur' : 'Sesle anlat'),
            ),
          ]),
        ),
        if (voiceInfo.isNotEmpty || heard.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: p.info.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
              child: Text([if (heard.isNotEmpty) '“$heard”', if (voiceInfo.isNotEmpty) voiceInfo].join('\n'), style: const TextStyle(fontSize: 12.5, height: 1.35)),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            children: [
              label('Ne zaman çalıştın?'),
              _whenBox(p),
              label('Ders, konu, kazanım', need: true, ok: topic != null && (kz.isEmpty || kazanim != null)),
              step(1, 'TYT / AYT', true),
              SegmentedButton<String>(
                showSelectedIcon: false,
                emptySelectionAllowed: true,
                segments: [for (final e in exams) ButtonSegment(value: e.id, label: Text(e.id.toUpperCase()))],
                selected: {?et?.id},
                onSelectionChanged: (v) => setState(() {
                  exam = v.firstOrNull;
                  subject = null;
                  topic = null;
                  kazanim = null;
                }),
              ),
              step(2, 'Ders', et != null),
              if (et != null)
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final sb in subjects)
                    ChoiceChip(
                      label: Text(sb.name),
                      selected: subject == sb,
                      onSelected: (_) => setState(() {
                        subject = sb;
                        topic = null;
                        kazanim = null;
                      }),
                    ),
                ]),
              step(3, 'Konu', subject != null),
              if (subject != null)
                DropdownButtonFormField<Topic>(
                  key: ValueKey('t-${subject!.id}'),
                  isExpanded: true,
                  initialValue: topic,
                  decoration: InputDecoration(labelText: '${subject!.name} konusu'),
                  items: [for (final t in subject!.topics) DropdownMenuItem(value: t, child: Text(t.name, overflow: TextOverflow.ellipsis))],
                  onChanged: (t) => setState(() {
                    topic = t;
                    kazanim = null;
                  }),
                ),
              step(4, 'Kazanım / öğrenme çıktısı', topic != null),
              if (topic != null && kz.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey('k-${topic!.id}'),
                  isExpanded: true,
                  initialValue: kazanim,
                  decoration: const InputDecoration(labelText: 'Maarif öğrenme çıktısı'),
                  items: [
                    const DropdownMenuItem(value: _whole, child: Text('Konunun geneli (birden çok çıktı)')),
                    for (final k in kz) DropdownMenuItem(value: k.code, child: Text('${k.code} ${k.text}', overflow: TextOverflow.ellipsis, maxLines: 2)),
                  ],
                  onChanged: (v) => setState(() => kazanim = v),
                ),
              if (topic != null && kz.isEmpty)
                Text('Bu başlık MEB Maarif programında ayrı bir öğrenme çıktısı değil (YKS ortak konusu); kazanım seçmen gerekmez.',
                    style: TextStyle(color: p.muted, fontSize: 12.5)),
              label('Bölümler'),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: (diff == 0 ? p.success : const Color(0xFFF59E0B)).withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      diff == 0
                          ? 'Kronometre: ${fmtMinutes(measured)} • bölümlerin toplamı aynı'
                          : 'Kronometre: ${fmtMinutes(measured)} • bölümler: ${fmtMinutes(total)} (${diff > 0 ? '+' : ''}$diff dk)',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (diff != 0)
                    TextButton(
                      onPressed: () => setState(() => segs.last.setMin(segs.last.minutes - diff)),
                      child: const Text('Son bölümle eşitle'),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < segs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Text('${i + 1}. bölüm', style: const TextStyle(fontWeight: FontWeight.w800)),
                        if (segs[i].range.isNotEmpty)
                          Text('  ${segs[i].range}', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        if (segs.length > 1)
                          TextButton.icon(
                            onPressed: () => setState(() {
                              final x = segs.removeAt(i);
                              final t = segs[i == 0 ? 0 : i - 1];
                              t.setMin(t.minutes + x.minutes);
                            }),
                            icon: const Icon(Icons.merge_rounded, size: 16),
                            label: Text(i == 0 ? 'Sonrakiyle birleştir' : 'Öncekiyle birleştir', style: const TextStyle(fontSize: 12)),
                          ),
                      ]),
                      if (segs.length > 1) ...[
                        TextField(
                          controller: segs[i].name,
                          decoration: const InputDecoration(
                            labelText: 'Bu bölümde ne çalıştın?',
                            hintText: 'Paragraf, Newton, konu videosu… (boşsa üstteki konu)',
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() {
                            segs[i].topic = _topicOf(v);
                            if (fold(v).contains('video')) segs[i].kind = 'video';
                          }),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 4),
                          child: Text(
                            segs[i].topic != null
                                ? 'Konu: ${segs[i].topic!.unit.subject.fullName} • ${segs[i].topic!.name}'
                                : (topic != null ? 'Konu: üstteki (${topic!.name})' : 'Konu: üstte seçeceğin konu'),
                            style: TextStyle(color: segs[i].topic != null ? p.success : p.muted, fontSize: 12),
                          ),
                        ),
                      ],
                      Row(children: [
                        for (final d in [-5, -1])
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: '$d dk',
                            onPressed: () => setState(() => segs[i].setMin(segs[i].minutes + d)),
                            icon: Text('$d', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        SizedBox(
                          width: 70,
                          child: TextField(
                            controller: segs[i].min,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(labelText: 'dk', isDense: true),
                            onChanged: (t) => setState(() => segs[i].minutes = (int.tryParse(t) ?? 1).clamp(1, 900)),
                          ),
                        ),
                        for (final d in [1, 5])
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: '+$d dk',
                            onPressed: () => setState(() => segs[i].setMin(segs[i].minutes + d)),
                            icon: Text('+$d', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                      ]),
                      const SizedBox(height: 4),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final (k, name, icon) in swKinds)
                          ChoiceChip(
                            avatar: Icon(icon, size: 16),
                            label: Text(name, style: const TextStyle(fontSize: 12.5)),
                            selected: segs[i].kind == k,
                            onSelected: (_) => setState(() => segs[i].kind = k),
                          ),
                      ]),
                      if (segs[i].solves) ...[
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          numField(segs[i].q, 'Soru'),
                          numField(segs[i].c, 'Doğru'),
                          numField(segs[i].w, 'Yanlış'),
                          Text('Boş: ${segs[i].blank}', style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
                        ]),
                        if (segs[i].error != null)
                          Padding(padding: const EdgeInsets.only(top: 4), child: Text(segs[i].error!, style: TextStyle(color: p.danger, fontSize: 12))),
                      ],
                    ]),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    final last = segs.last;
                    if (last.minutes < 2) return;
                    final half = last.minutes ~/ 2;
                    last.setMin(last.minutes - half);
                    segs.add(_Seg(half, 'kitap'));
                  }),
                  icon: const Icon(Icons.call_split_rounded, size: 18),
                  label: const Text('Son bölümü ikiye ayır'),
                ),
              ),
              label('Nerede çalıştın?', ok: place.isNotEmpty),
              PlaceChips(value: place, onChanged: (v) => setState(() => place = v)),
              label('Şu an kendini nasıl hissediyorsun?', need: true, ok: mood != null),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (var i = 0; i < moods.length; i++)
                  ChoiceChip(
                    tooltip: moodNames[i],
                    label: Text(moods[i], style: const TextStyle(fontSize: 20)),
                    selected: mood == i + 1,
                    onSelected: (_) => setState(() => mood = i + 1),
                  ),
              ]),
              label('Bu süreyi iyi değerlendirdin mi?', need: true, ok: rating != null),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 0; i < ratings.length; i++)
                  ChoiceChip(label: Text(ratings[i]), selected: rating == i + 1, onSelected: (_) => setState(() => rating = i + 1)),
              ]),
              label('Kısa not'),
              TextField(
                controller: note,
                maxLines: 2,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(hintText: 'Ör. "Açısal hızda takıldım, yarın tekrar"', border: OutlineInputBorder(), isDense: true),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: note.text.trim().isEmpty ? null : () => _applyVoice(note.text),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: const Text('Nottan doldur (klavyenin 🎤 tuşuyla söylediğini de doldurur)'),
                ),
              ),
              const SizedBox(height: 6),
              Text('Kaydedince her bölüm ayrı kayıt olur: Bugün ve günün akışına, ders/konu/kazanım istatistiklerine ve haftalık hedeflerine kendiliğinden işlenir.',
                  style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
            child: Row(children: [
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Kronometre silinsin mi?'),
                      content: const Text('Bu süre kaydedilmeden sıfırlanır.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
                      ],
                    ),
                  );
                  if (ok != true || !context.mounted) return;
                  s.swReset(undoable: true);
                  Navigator.pop(context);
                },
                child: Text('Sil', style: TextStyle(color: p.danger)),
              ),
              const Spacer(),
              if (missing != null && tried)
                Flexible(child: Text(missing!, style: TextStyle(color: p.danger, fontSize: 12), textAlign: TextAlign.right)),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check_rounded), label: const Text('Kaydet')),
            ]),
          ),
        ),
      ]),
    );
  }
}
