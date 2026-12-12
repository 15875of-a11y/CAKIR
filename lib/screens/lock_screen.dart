import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:material_ui/material_ui.dart';

import '../cloud/cloud.dart';
import '../fx/alarm_fx.dart';
import '../lock.dart';
import '../models.dart';
import '../util.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'routine_screen.dart' show openRoutineScreen;
import 'auto_track_screen.dart' show CopyField, KeyValues, SetupStep;

void openLockScreen(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LockScreen()));

const _warn = Color(0xFFF59E0B);

String get _appUrl {
  final b = Uri.base;
  return Uri(scheme: b.scheme, host: b.host, port: b.hasPort ? b.port : null, path: b.path).toString();
}

String _screenUrl(String e) => '$_appUrl?ekran=$e';

// ---------------------------------------------------------------------------
// Alarm bekçisi: uygulama açıkken saati gelince tam ekran alarm.
// ---------------------------------------------------------------------------

class AlarmWatcher extends StatefulWidget {
  const AlarmWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<AlarmWatcher> createState() => _AlarmWatcherState();
}

class _AlarmWatcherState extends State<AlarmWatcher> {
  Timer? _t;
  bool _showing = false;
  bool _startHandled = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 15), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openStartScreen();
      _check();
    });
  }

  void _openStartScreen() {
    if (_startHandled || !mounted) return;
    _startHandled = true;
    final e = startScreen();
    if (e == 'kilit') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LockStatusScreen()));
    } else if (e == 'alarm') {
      final s = AppScope.of(context);
      if (!satToday(s)) _ring(currentSlot(s));
    }
  }

  void _check() {
    if (!mounted || _showing) return;
    final s = AppScope.of(context);
    if (alarmDue(s)) _ring(currentSlot(s));
  }

  Future<void> _ring(AlarmSlot? slot) async {
    if (_showing) return;
    _showing = true;
    alarmNotify('ÇAKIR • ${slot?.title ?? 'Çalışma saati'}!', '${slot?.detail ?? ''} — uygulamaya "${slot?.word ?? 'oturuyorum'}" yaz.');
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (_, _, _) => AlarmScreen(slot: slot),
        transitionDuration: Duration.zero,
      ),
    );
    _showing = false;
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

// ---------------------------------------------------------------------------
// Alarm ekranı: "oturuyorum" yazana kadar çalar, titrer, yanıp söner.
// ---------------------------------------------------------------------------

List<(String, int)> alarmPlan(AppState s, AlarmSlot? slot) => planFor(s, slot, today());

class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key, this.slot});
  final AlarmSlot? slot;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  final _ctl = TextEditingController();
  Timer? _blink;
  bool _on = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _blink = Timer.periodic(const Duration(milliseconds: 450), (_) {
      setState(() => _on = !_on);
      if (_on) HapticFeedback.heavyImpact();
    });
    _start();
  }

  void _start() {
    alarmStart(torch: true);
    _started = true;
  }

  @override
  void dispose() {
    _blink?.cancel();
    alarmStop();
    _ctl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!isSitWord(_ctl.text)) {
      HapticFeedback.vibrate();
      setState(() {});
      return;
    }
    final s = AppScope.of(context);
    s.updateSettings((x) => x.sitAt = DateTime.now());
    cloud.pushStats();
    alarmStop();
    Navigator.of(context).pop();
    toast(context, 'Helal! Şimdi ilk görevle başla 💪');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = gateOf(s);
    final slot = widget.slot;
    final word = slot?.word ?? 'oturuyorum';
    final plan = alarmPlan(s, slot);
    final now = TimeOfDay.now();
    final bg = _on ? const Color(0xFFFFFFFF) : const Color(0xFFDC2626);
    final fg = _on ? const Color(0xFFDC2626) : const Color(0xFFFFFFFF);
    final wrong = _ctl.text.isNotEmpty && !isSitWord(_ctl.text) && _ctl.text.length >= 8;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: bg,
        body: GestureDetector(
          onTap: () {
            // iOS'ta ses ancak dokunuşla başlar.
            if (_started) alarmStart(torch: false);
          },
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.alarm_rounded, size: plan.isEmpty ? 96 : 64, color: fg),
                        const SizedBox(height: 8),
                        Text(
                          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(fontSize: 64, fontWeight: FontWeight.w900, color: fg, height: 1),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          (slot?.title ?? 'Çalışma saati').toUpperCase(),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: fg, letterSpacing: 2),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          slot?.block != null
                              ? slot!.detail
                              : (g.left > 0
                                    ? 'Bugün ${g.left} işin var (~${g.minutesLeft} dk). Masaya otur.'
                                    : 'Masaya otur, bugünün planına başla.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 17, color: fg, fontWeight: FontWeight.w700),
                        ),
                        if (plan.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            decoration: BoxDecoration(color: fg.withValues(alpha: .12), borderRadius: BorderRadius.circular(18)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bu blokta yapacakların',
                                  style: TextStyle(color: fg, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 6),
                                for (var i = 0; i < plan.length; i++)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Row(
                                      children: [
                                        Text(
                                          '${i + 1}. ',
                                          style: TextStyle(color: fg, fontWeight: FontWeight.w800),
                                        ),
                                        Expanded(
                                          child: Text(
                                            plan[i].$1,
                                            style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        Text(
                                          '~${plan[i].$2} dk',
                                          style: TextStyle(color: fg, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 28),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(22)),
                          child: Column(
                            children: [
                              const Text(
                                'Susmam için yaz:',
                                style: TextStyle(color: Color(0xFFBBBBBB), fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                word,
                                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 1),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _ctl,
                                autofocus: true,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => _submit(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: const Color(0xFF222222),
                                  hintText: 'buraya yaz',
                                  hintStyle: const TextStyle(color: Color(0xFF666666)),
                                  errorText: wrong ? 'Tam olarak "$word" yaz' : null,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF22C55E),
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                  ),
                                  onPressed: isSitWord(_ctl.text) ? _submit : null,
                                  child: Text(
                                    slot?.isStudy == false ? 'Tamam, hazırım' : 'Tamam, oturdum',
                                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text('Ses gelmiyorsa ekrana bir kez dokun.', style: TextStyle(color: fg.withValues(alpha: .8), fontSize: 12.5)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kilit durumu (Kısayollar ?ekran=kilit ile açar)
// ---------------------------------------------------------------------------

class LockStatusScreen extends StatelessWidget {
  const LockStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final g = gateOf(s);
    final tasks = s.tasksOn(DateTime.now()).where((t) => !t.done).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Kilit')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Icon(g.open ? Icons.lock_open_rounded : Icons.lock_rounded, size: 84, color: g.open ? p.success : p.danger),
              const SizedBox(height: 10),
              Text(
                g.open ? 'Kilit açık!' : 'Şu an diğer uygulamaları açamazsın',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: g.open ? p.success : p.text),
              ),
              const SizedBox(height: 8),
              Text(
                g.open
                    ? 'Bugünkü işlerini bitirdin. Keyfini çıkar, yarın görüşürüz.'
                    : 'Bugünkü ${g.left} işini bitir, kilit kendiliğinden açılır. Toplam ~${g.minutesLeft} dk.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              Bar(value: g.progress, color: g.open ? p.success : _warn, height: 10),
              const SizedBox(height: 16),
              for (final t in tasks.take(8))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(Icons.radio_button_unchecked_rounded, color: p.muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        Text('${t.minutes} dk', style: TextStyle(color: p.muted)),
                      ],
                    ),
                  ),
                ),
              if (g.homeworkLeft > 0)
                Text(
                  '+ ${g.homeworkLeft} ödev teslimi bugün ya da geçmiş',
                  style: TextStyle(color: p.danger, fontWeight: FontWeight.w700),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Görevlere git'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bugün ekranında küçük kilit şeridi.
class LockBanner extends StatelessWidget {
  const LockBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (!s.settings.lockOn) return const SizedBox.shrink();
    final p = Palette.of(context);
    final g = gateOf(s);
    final c = g.open ? p.success : p.danger;
    return Panel(
      onTap: () => openLockScreen(context),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderColor: c.withValues(alpha: .5),
      child: Row(
        children: [
          Icon(g.open ? Icons.lock_open_rounded : Icons.lock_rounded, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.open ? 'Kilit açıldı 🎉' : 'Uygulamalar kilitli • ${g.left} iş kaldı',
                  style: TextStyle(fontWeight: FontWeight.w800, color: c),
                ),
                const SizedBox(height: 5),
                Bar(value: g.progress, color: c),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kilit ve alarm ayarları + Kısayollar kurulumu
// ---------------------------------------------------------------------------

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  int _guide = 0; // 0 yok, 1 kilit, 2 alarm, 3 Saat uygulaması

  @override
  void initState() {
    super.initState();
    if (cloud.signedIn) cloud.loadIngestToken();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final st = s.settings;
    final g = gateOf(s);
    return Scaffold(
      appBar: AppBar(title: const Text('Kilit ve alarm')),
      body: ListenableBuilder(
        listenable: cloud,
        builder: (context, _) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: [
                // --- Kilit
                const SectionTitle('Kilit modu', padding: EdgeInsets.fromLTRB(4, 8, 4, 12)),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: Icon(Icons.lock_rounded, color: st.lockOn ? p.danger : p.muted),
                        title: const Text('Görevler bitmeden uygulamaları kilitle'),
                        subtitle: const Text('Instagram, YouTube, oyun… açınca "Şu an açamazsın" der ve seni Çakır\'a geri yollar'),
                        value: st.lockOn,
                        onChanged: (v) => s.updateSettings((x) => x.lockOn = v),
                      ),
                      ListTile(
                        leading: Icon(g.open ? Icons.lock_open_rounded : Icons.hourglass_top_rounded, color: g.open ? p.success : _warn),
                        title: Text(g.open ? 'Bugün tamam: kilit açık' : 'Bugün ${g.left} iş kaldı (~${g.minutesLeft} dk)'),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Bar(value: g.progress, color: g.open ? p.success : _warn),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _GuideToggle(
                  open: _guide == 1,
                  title: 'Kilidi telefona/tablete kur (Kısayollar)',
                  onTap: () => setState(() => _guide = _guide == 1 ? 0 : 1),
                ),
                if (_guide == 1) const _LockGuide(),
                // --- Alarm
                const SectionTitle('Çalışma alarmı'),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: Icon(Icons.alarm_rounded, color: st.alarmOn ? p.accent : p.muted),
                        title: const Text('Çalışma saatinde alarm'),
                        subtitle: const Text('Çalar, titrer, ekran ve fener yanıp söner; "oturuyorum" yazana kadar susmaz'),
                        value: st.alarmOn,
                        onChanged: (v) {
                          if (v) alarmAskNotify();
                          s.updateSettings((x) => x.alarmOn = v);
                        },
                      ),
                      for (var d = DateTime.monday; d <= DateTime.sunday; d++) _AlarmDayRow(weekday: d),
                      ListTile(
                        leading: Icon(Icons.view_week_rounded, color: p.accent),
                        title: const Text('Haftalık programdaki bloklara alarm ekle'),
                        subtitle: const Text('Her bloğun yanındaki ⏰ ile; alarm o bloğun saatini, süresini ve planını yazar'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => openRoutineScreen(context),
                      ),
                      ListTile(
                        leading: const Icon(Icons.play_circle_rounded),
                        title: const Text('Alarmı şimdi dene'),
                        onTap: () => Navigator.of(context, rootNavigator: true).push(
                          PageRouteBuilder(
                            pageBuilder: (_, _, _) => AlarmScreen(slot: alarmsFor(s, DateTime.now()).firstOrNull),
                            transitionDuration: Duration.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _GuideToggle(
                  open: _guide == 2,
                  title: 'Uygulama kapalıyken de çalsın (Kısayollar)',
                  onTap: () => setState(() => _guide = _guide == 2 ? 0 : 2),
                ),
                if (_guide == 2) const _AlarmGuide(),
                const SizedBox(height: 10),
                _GuideToggle(
                  open: _guide == 3,
                  title: 'Telefonun Saat uygulamasına kur (en sağlam yol)',
                  onTap: () => setState(() => _guide = _guide == 3 ? 0 : 3),
                ),
                if (_guide == 3) const _ClockGuide(),
                const SizedBox(height: 14),
                Text(
                  'Neden Kısayollar? Web uygulamaları iOS\'ta diğer uygulamaları kendi başına engelleyemez; Duolingo bunu '
                  'App Store\'daki uygulamasıyla ve Apple\'ın Ekran Süresi iznini alarak yapıyor. Kısayollar otomasyonu aynı işi görür: '
                  'seçtiğin uygulama açılınca Çakır\'a sorar, işin bitmediyse seni geri yollar.',
                  style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuideToggle extends StatelessWidget {
  const _GuideToggle({required this.open, required this.title, required this.onTap});
  final bool open;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Icon(Icons.bolt_rounded, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: p.muted),
        ],
      ),
    );
  }
}

class _AlarmDayRow extends StatelessWidget {
  const _AlarmDayRow({required this.weekday});
  final int weekday;
  static const _names = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final custom = s.settings.alarmTimes[weekday];
    final day = DateTime(2024, 1, weekday); // 1 Ocak 2024 Pazartesi
    final m = alarmMinuteFor(s, day);
    return ListTile(
      dense: true,
      enabled: s.settings.alarmOn,
      leading: SizedBox(
        width: 84,
        child: Text(_names[weekday - 1], style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      title: Text(
        m == null ? 'Alarm yok' : fmtHm(m),
        style: TextStyle(fontWeight: FontWeight.w800, color: m == null ? p.faint : p.text),
      ),
      subtitle: Text(custom == null ? (m == null ? 'Rutinde çalışma bloğu yok' : 'Rutindeki ilk çalışma bloğu') : 'Elle ayarlandı'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (custom != null)
            IconButton(
              tooltip: 'Rutine dön',
              onPressed: () => s.updateSettings((x) => x.alarmTimes.remove(weekday)),
              icon: const Icon(Icons.restart_alt_rounded),
            ),
          IconButton(
            tooltip: 'Kapat',
            onPressed: () => s.updateSettings((x) => x.alarmTimes[weekday] = -1),
            icon: const Icon(Icons.alarm_off_rounded),
          ),
        ],
      ),
      onTap: () async {
        final t = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: (m ?? 960) ~/ 60, minute: (m ?? 960) % 60),
        );
        if (t != null) s.updateSettings((x) => x.alarmTimes[weekday] = t.hour * 60 + t.minute);
      },
    );
  }
}

String _rpcUrl(String fn) => '${cloud.url}/rest/v1/rpc/$fn';

class _NeedCloud extends StatelessWidget {
  const _NeedCloud();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text('Bunun için hesabına giriş yapmış olman gerekiyor (Ayarlar → Hesap).', style: TextStyle(color: p.danger)),
    );
  }
}

class _LockGuide extends StatelessWidget {
  const _LockGuide();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final token = cloud.ingestToken;
    if (!cloud.signedIn || token == null) return const _NeedCloud();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SetupStep(n: 1, text: 'Kısayollar → Otomasyon → + → "Uygulama".'),
            const SetupStep(
              n: 2,
              text:
                  '"Seç" → kilitlemek istediğin uygulamaları işaretle (Instagram, TikTok, YouTube, oyunlar…) → '
                  'sadece "Açıldığında" → "Hemen Çalıştır" → İleri → Yeni Boş Otomasyon.',
            ),
            const SetupStep(n: 3, text: '"URL\'nin İçeriğini Al" ekle. URL:'),
            CopyField(label: 'URL', value: _rpcUrl('cakir_kilit')),
            const SetupStep(n: 4, text: 'Oka dokun → Yöntem POST → Başlık ekle: apikey ='),
            CopyField(label: 'apikey', value: cloud.anonKey),
            const SetupStep(n: 5, text: 'İstek Gövdesi: JSON → Metin alanı:'),
            KeyValues(rows: [('p_token', token)]),
            CopyField(label: 'Gövde', value: jsonEncode({'p_token': token})),
            const SetupStep(n: 6, text: '"Eğer" ekle → "URL\'nin İçeriği" → "şunu içerir" → KILITLI'),
            const CopyField(label: 'Koşul', value: 'KILITLI'),
            const SetupStep(n: 7, text: 'Eğer\'in içine: "Bildirim Göster" (içerik: URL\'nin İçeriği) ve "URL\'leri Aç":'),
            CopyField(label: 'Çakır', value: _screenUrl('kilit')),
            const SetupStep(
              n: 8,
              text: 'Bitti. Artık o uygulamaları açınca işin bitmediyse "Şu an açamazsın" der ve Çakır\'ın kilit ekranı açılır.',
            ),
            const SizedBox(height: 8),
            Text(
              'İpucu: Çakır\'ı Safari\'de "Ana Ekrana Ekle" ile eklediysen bildirim ve ses daha güvenilir çalışır. '
              'Kilit, uygulamaya bugün hiç girmediysen de kapalı kalır.',
              style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClockGuide extends StatelessWidget {
  const _ClockGuide();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final token = cloud.ingestToken;
    final today = alarmsFor(s, DateTime.now());
    Widget head(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 2),
      child: Text(
        t,
        style: TextStyle(color: p.accent, fontWeight: FontWeight.w800),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Çakır bir web uygulaması; Saat uygulamasına kendi başına alarm kuramaz. Alarmı iPhone\'un Kısayollar '
              'uygulaması kurar. Bir kez "$clockShortcutName" kısayolunu oluştur, sonra aşağıdaki butona basınca '
              'günün alarmları etiketleriyle Saat uygulamasına kurulur.',
              style: TextStyle(color: p.muted, height: 1.4, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Text(
              'Bugün kurulacaklar',
              style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            if (today.isEmpty)
              Text('Bugün alarm yok. Haftalık programda bloklara ⏰ ekle.', style: TextStyle(color: p.faint, fontSize: 12.5))
            else
              for (final a in today)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('${fmtHm(a.minute)}  •  ${clockLabel(s, a, DateTime.now())}', style: const TextStyle(fontSize: 12.5)),
                ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: today.isEmpty ? null : () => installClockAlarms(context),
                icon: const Icon(Icons.alarm_add_rounded),
                label: const Text('Bugünkü alarmları Saat uygulamasına kur'),
              ),
            ),
            head('1) "$clockShortcutName" kısayolunu bir kez oluştur'),
            const SetupStep(n: 1, text: 'Kısayollar → sağ üstte + (yeni kısayol) → üstteki adı değiştir:'),
            const CopyField(label: 'Ad', value: clockShortcutName),
            const SetupStep(n: 2, text: '"Metni Ayır" ekle → girdi: Kısayol Girdisi → ayırıcı: Yeni Satırlar.'),
            const SetupStep(n: 3, text: '"Her Biri ile Yinele" ekle. İçine sırayla:'),
            const SetupStep(n: 4, text: '"Metni Ayır" → girdi: Tekrar Öğesi → ayırıcı: Özel →'),
            const CopyField(label: 'Ayırıcı', value: ' | '),
            const SetupStep(n: 5, text: '"Listeden Öğe Al" → İlk Öğe. Hemen altına "Girdiden Tarihleri Al" (saati tarihe çevirir).'),
            const SetupStep(n: 6, text: 'Bir "Listeden Öğe Al" daha → girdi: 4. adımdaki Ayrılmış Metin → Son Öğe.'),
            const SetupStep(n: 7, text: '"Alarm Oluştur" ekle → Saat: Tarihler (5. adım) → Etiket: Öğe (6. adım). Bitti.'),
            const SetupStep(n: 8, text: 'Çakır\'a dön, yukarıdaki butona bas. Kısayollar açılıp alarmları kurar.'),
            head('2) İstersen her sabah kendiliğinden'),
            if (!cloud.signedIn || token == null)
              const _NeedCloud()
            else ...[
              const SetupStep(n: 1, text: 'Otomasyon → + → "Günün Saati" → ilk alarmından önce (ör. 06:30) → Günlük → "Hemen Çalıştır".'),
              const SetupStep(n: 2, text: '"URL\'nin İçeriğini Al" → URL, POST, apikey başlığı ve gövde:'),
              CopyField(label: 'URL', value: _rpcUrl('cakir_alarm_listesi')),
              CopyField(label: 'apikey', value: cloud.anonKey),
              CopyField(label: 'Gövde', value: jsonEncode({'p_token': token})),
              const SetupStep(n: 3, text: '"Kısayolu Çalıştır" ekle → $clockShortcutName → girdi: URL\'nin İçeriği.'),
              Padding(
                padding: const EdgeInsets.only(left: 32, top: 4),
                child: Text(
                  'Bunun için Supabase\'de 003_kilit_alarm.sql dosyasının son hali çalışmış olmalı.',
                  style: TextStyle(color: p.faint, fontSize: 11.5),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Kontrol: Saat → Alarmlar listesinde "Çakır • …" etiketli alarmlar görünmeli. Görünmüyorsa kısayolda '
              '"Alarm Oluştur"dan önce "Sonucu Göster" ekleyip neyin geldiğine bak. '
              'Saat alarmı tek dokunuşla susar; "oturuyorum" yazdırmak istersen Çakır alarmını da açık tut.',
              style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlarmGuide extends StatelessWidget {
  const _AlarmGuide();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = AppScope.of(context);
    final token = cloud.ingestToken;
    if (!cloud.signedIn || token == null) return const _NeedCloud();
    final times = <String>{
      for (var d = 1; d <= 7; d++)
        for (final a in alarmsFor(s, DateTime(2024, 1, d))) fmtHm(a.minute),
    }.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SetupStep(
              n: 1,
              text:
                  'Kısayollar → Otomasyon → + → "Günün Saati" → saat: ${times.isEmpty ? 'alarm saatin' : times.join(', ')} '
                  '(her farklı saat için ayrı otomasyon) → Günlük → "Hemen Çalıştır".',
            ),
            const SetupStep(n: 2, text: '"URL\'leri Aç" ekle (alarm ekranını açar):'),
            CopyField(label: 'Çakır', value: _screenUrl('alarm')),
            const SetupStep(n: 3, text: '"Yinele" ekle → 60 kez. İçine sırayla:'),
            const SetupStep(n: 4, text: '"URL\'nin İçeriğini Al" → URL aşağıda, POST, apikey başlığı ve gövde kilitteki gibi:'),
            CopyField(label: 'URL', value: _rpcUrl('cakir_alarm')),
            CopyField(label: 'apikey', value: cloud.anonKey),
            CopyField(label: 'Gövde', value: jsonEncode({'p_token': token})),
            const SetupStep(n: 5, text: '"Eğer" → URL\'nin İçeriği → "şunu içermez" → BEKLIYOR → içine "Bu Kısayolu Durdur".'),
            const CopyField(label: 'Koşul', value: 'BEKLIYOR'),
            const SetupStep(
              n: 6,
              text:
                  'Eğer\'in altına: "Feneri Ayarla: Aç" → "Cihazı Titret" (varsa) → "Metni Seslendir": '
                  '"Çalışma saati! Çakır\'a oturuyorum yaz" → "Bekle 1 sn" → "Feneri Ayarla: Kapat" → "Bekle 3 sn".',
            ),
            const SetupStep(n: 7, text: 'Bitti. Uygulamada "oturuyorum" yazınca birkaç saniye içinde susar.'),
            const SizedBox(height: 8),
            Text(
              'Sesin duyulması için telefon sessizde olmasın. Alarm saatini değiştirirsen otomasyondaki saati de güncelle.',
              style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uygulamanın kısayol adresi (test için).
String lockDeepLink(String e) => _screenUrl(e);

/// Ayarlar satırı için özet.
String lockSummary(AppState s) {
  final st = s.settings;
  final parts = <String>[
    st.lockOn ? 'Kilit açık' : 'Kilit kapalı',
    if (st.alarmOn)
      switch (alarmMinuteFor(s, DateTime.now())) {
        final m? => 'bugün alarm ${fmtHm(m)}',
        null => 'bugün alarm yok',
      }
    else
      'alarm kapalı',
  ];
  return parts.join(' • ');
}

/// Bugünün alarmlarını "Çakır Alarm" kısayoluyla telefonun Saat uygulamasına kurar.
Future<void> installClockAlarms(BuildContext context) async {
  final s = AppScope.read(context);
  final text = clockShortcutText(s, DateTime.now());
  if (text.isEmpty) {
    toast(context, 'Bugün alarm yok. Haftalık programda bir bloğa ⏰ ekle.');
    return;
  }
  final ok = await launchUrl(clockShortcutUri(text, back: _appUrl), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    toast(context, 'Kısayollar açılamadı. Önce "$clockShortcutName" kısayolunu kur (Ayarlar → Kilit ve alarm).');
  }
}
