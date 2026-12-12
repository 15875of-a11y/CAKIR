import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../cloud/admin_data.dart' show fmtClockHm;
import '../cloud/app_usage.dart';
import '../cloud/cloud.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'admin/admin_widgets.dart' show DayBars;

void openAutoTrack(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AutoTrackScreen()));

/// Otomatik çalışma takibi: iPad Kısayollar, Notes+ açılınca/kapanınca kayıt yollar.
class AutoTrackScreen extends StatefulWidget {
  const AutoTrackScreen({super.key});

  @override
  State<AutoTrackScreen> createState() => _AutoTrackScreenState();
}

class _AutoTrackScreenState extends State<AutoTrackScreen> {
  Timer? _timer;
  bool _showSetup = false;

  @override
  void initState() {
    super.initState();
    cloud.fetchUsage().then((_) {
      if (mounted && cloud.usageEvents.isEmpty) setState(() => _showSetup = true);
    });
    cloud.loadIngestToken();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => cloud.fetchUsage());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Otomatik takip'),
        actions: [
          IconButton(onPressed: cloud.fetchUsage, icon: const Icon(Icons.refresh_rounded), tooltip: 'Yenile'),
        ],
      ),
      body: ListenableBuilder(
        listenable: cloud,
        builder: (context, _) {
          if (!cloud.signedIn) {
            return const EmptyState(icon: Icons.cloud_off_rounded, title: 'Giriş gerekli', message: 'Otomatik takip için hesabına giriş yap.');
          }
          final now = DateTime.now();
          final spans = buildSpans(cloud.usageEvents, now);
          final d = usageOn(spans, dayOf(now));
          final week = dailyUsageMinutes(spans, now);
          return RefreshIndicator(
            onRefresh: cloud.fetchUsage,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                  children: [
                    Panel(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Row(children: [
                        Icon(Icons.auto_mode_rounded, color: p.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '$trackedApp açıldığında ve kapandığında iPad\'deki Kısayollar ÇAKIR\'a haber verir. '
                            'Sen bir şey girmeden çalışma sürelerin, giriş-çıkış saatlerin ve araların burada çıkar.',
                            style: TextStyle(color: p.muted, height: 1.4, fontSize: 13),
                          ),
                        ),
                      ]),
                    ),
                    if (!cloud.usageReady && cloud.usageEvents.isEmpty) ...[
                      const SizedBox(height: 10),
                      Panel(
                        borderColor: p.danger.withValues(alpha: 0.5),
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Takip tablosu okunamadı. Yönetici Supabase\'de "002_otomatik_takip.sql" dosyasını çalıştırmamış olabilir.',
                          style: TextStyle(color: p.danger),
                        ),
                      ),
                    ],
                    const SectionTitle('Bugün'),
                    LayoutBuilder(builder: (context, c) {
                      final w = c.maxWidth > 640 ? (c.maxWidth - 30) / 4 : (c.maxWidth - 10) / 2;
                      final br = d.breaks;
                      final tiles = [
                        StatTile(label: '$trackedApp ile çalışma', value: fmtMinutes(d.minutes), icon: Icons.timer_rounded, color: p.success,
                            sub: spans.any((s) => s.live) ? 'şu an açık' : null),
                        StatTile(label: 'Oturum', value: '${d.sessions}', icon: Icons.layers_rounded, sub: d.sessions > 0 ? 'en uzun ${fmtMinutes(d.longest)}' : null),
                        StatTile(label: 'İlk giriş', value: d.first == null ? '—' : fmtClockHm(d.first!), icon: Icons.login_rounded, color: p.info,
                            sub: d.last == null ? null : 'son ${spans.any((s) => s.live) ? 'şu an' : fmtClockHm(d.last!)}'),
                        StatTile(label: 'Ara', value: br.isEmpty ? '—' : fmtMinutes(br.fold(0, (a, b) => a + b)), icon: Icons.coffee_rounded,
                            color: p.muted, sub: br.isEmpty ? null : '${br.length} ara'),
                      ];
                      return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
                    }),
                    const SectionTitle('Bugünün akışı'),
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: d.spans.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text('Bugün henüz $trackedApp kaydı yok.', style: TextStyle(color: p.muted)),
                            )
                          : Column(children: [
                              for (var i = 0; i < d.spans.length; i++) ...[
                                if (i > 0) _BreakRow(minutes: d.breaks[i - 1]),
                                _SpanRow(span: d.spans[i]),
                              ],
                            ]),
                    ),
                    const SectionTitle('Son 7 gün'),
                    Panel(child: DayBars(values: week, now: now, color: p.success)),
                    SectionTitle('Kurulum', trailing: TextButton(
                      onPressed: () => setState(() => _showSetup = !_showSetup),
                      child: Text(_showSetup ? 'Gizle' : 'Göster'),
                    )),
                    if (_showSetup) const _SetupGuide(),
                    const SectionTitle('Son kayıtlar'),
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: cloud.usageEvents.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text('Henüz kayıt gelmedi. Kurulumdan sonra kısayolu bir kez elle çalıştırıp burayı yenile.', style: TextStyle(color: p.muted)),
                            )
                          : Column(children: [
                              for (final e in cloud.usageEvents.reversed.take(12))
                                ListTile(
                                  dense: true,
                                  leading: Icon(e.open ? Icons.play_arrow_rounded : Icons.stop_rounded, color: e.open ? p.success : p.muted),
                                  title: Text('${e.app} ${e.open ? 'açıldı' : 'kapandı'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  trailing: Text('${relativeDay(dayOf(e.at))} ${fmtClockHm(e.at)}', style: TextStyle(color: p.muted, fontSize: 12.5)),
                                ),
                            ]),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SpanRow extends StatelessWidget {
  const _SpanRow({required this.span});
  final UsageSpan span;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListTile(
      leading: Icon(Icons.edit_note_rounded, color: span.live ? p.success : p.accent),
      title: Text(
        '${fmtClockHm(span.start)} – ${span.live ? 'şu an' : fmtClockHm(span.end)}',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        span.capped ? '${span.app} • kapanış kaydı yok, 4 saatte kesildi' : span.app,
        style: TextStyle(color: p.muted, fontSize: 12),
      ),
      trailing: Text(fmtMinutes(span.minutes), style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

class _BreakRow extends StatelessWidget {
  const _BreakRow({required this.minutes});
  final int minutes;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 0, 16, 0),
      child: Row(children: [
        Container(width: 2, height: 22, color: p.border),
        const SizedBox(width: 22),
        Icon(Icons.coffee_rounded, size: 15, color: p.muted),
        const SizedBox(width: 6),
        Text('Ara ${fmtMinutes(minutes)}', style: TextStyle(color: p.muted, fontSize: 12.5)),
      ]),
    );
  }
}

/// Kısayollar kurulum rehberi: kopyalanabilir değerlerle adım adım.
class _SetupGuide extends StatelessWidget {
  const _SetupGuide();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final token = cloud.ingestToken;
    String body(String kind) => jsonEncode({'p_token': token ?? '', 'p_app': trackedApp, 'p_kind': kind});
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Kişisel bağlantı kodun', style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          if (token == null)
            Text('Kod alınamadı. Yönetici Supabase kurulumunu bitirmemiş olabilir.', style: TextStyle(color: p.danger))
          else
            CopyField(label: 'Kod', value: token, secret: true),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              Expanded(
                child: Text('Bu kodu kimseyle paylaşma; kodu bilen senin adına kayıt yollayabilir.',
                    style: TextStyle(color: p.faint, fontSize: 11.5)),
              ),
              TextButton(
                onPressed: token == null ? null : () => _rotate(context),
                child: const Text('Yenile'),
              ),
            ]),
          ),
          const Divider(height: 28),
          SetupStep(n: 1, text: 'iPad\'de Kısayollar uygulamasını aç → alttan Otomasyon → sağ üstte +.'),
          SetupStep(n: 2, text: '"Uygulama"yı seç → Uygulama: $trackedApp → yalnızca "Açıldığında" işaretli olsun → "Hemen Çalıştır" seç → İleri.'),
          SetupStep(n: 3, text: '"Yeni Boş Otomasyon" → eylem ara: "URL\'nin İçeriğini Al" (Get Contents of URL) ekle.'),
          SetupStep(n: 4, text: 'URL alanına şunu yapıştır:'),
          CopyField(label: 'URL', value: cloud.ingestUrl),
          SetupStep(n: 5, text: 'Eylemdeki oka dokun → Yöntem: POST.'),
          SetupStep(n: 6, text: 'Başlıklar → "Yeni başlık ekle": Anahtar apikey, Değer:'),
          CopyField(label: 'apikey', value: cloud.anonKey),
          SetupStep(n: 7, text: 'İstek Gövdesi: JSON → üç "Metin" alanı ekle:'),
          KeyValues(rows: [('p_token', token ?? '—'), ('p_app', trackedApp), ('p_kind', 'open')]),
          SetupStep(n: 8, text: 'Bitti\'ye bas. Aynı adımları "Kapatıldığında" için tekrarla; tek fark p_kind = close.'),
          KeyValues(rows: const [('p_kind', 'close')]),
          SetupStep(n: 9, text: 'Deneme: otomasyonu açıp ▶︎ ile elle çalıştır, sonra bu sayfada "Son kayıtlar"a bak. "ok" dönerse tamamdır.'),
          const SizedBox(height: 10),
          Text('İstersen gövdeyi tek parça da kopyalayabilirsin:', style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: 6),
          CopyField(label: 'Açılış gövdesi', value: body('open')),
          CopyField(label: 'Kapanış gövdesi', value: body('close')),
          const SizedBox(height: 8),
          Text(
            'Not: Bölünmüş ekranda iOS "kapandı" bilgisini bazen geç yollar; birkaç dakikalık sapma olabilir. '
            '2 dakikadan kısa kesintiler tek oturum sayılır.',
            style: TextStyle(color: p.faint, fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Future<void> _rotate(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Kod yenilensin mi?'),
        content: const Text('Eski kod çalışmaz; iki otomasyondaki p_token değerini yenisiyle değiştirmen gerekir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yenile')),
        ],
      ),
    );
    if (ok == true) await cloud.loadIngestToken(rotate: true);
  }
}

class SetupStep extends StatelessWidget {
  const SetupStep({super.key, required this.n, required this.text});
  final int n;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
          child: Text('$n', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
      ]),
    );
  }
}

class KeyValues extends StatelessWidget {
  const KeyValues({super.key, required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Column(children: [for (final r in rows) CopyField(label: r.$1, value: r.$2, secret: r.$1 == 'p_token')]);
  }
}

class CopyField extends StatelessWidget {
  const CopyField({super.key, required this.label, required this.value, this.secret = false});
  final String label;
  final String value;
  final bool secret;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shown = secret && value.length > 8 ? '${value.substring(0, 4)}••••${value.substring(value.length - 4)}' : value;
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 32),
      child: Material(
        color: p.bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            Clipboard.setData(ClipboardData(text: value));
            HapticFeedback.selectionClick();
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label kopyalandı'), duration: const Duration(seconds: 1)));
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
            child: Row(children: [
              SizedBox(width: 92, child: Text(label, style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700))),
              Expanded(
                child: Text(shown, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
              ),
              Icon(Icons.copy_rounded, size: 16, color: p.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Bugün ekranı için küçük kart: bugünkü Notes+ süresi (kayıt varsa).
class AutoTrackCard extends StatelessWidget {
  const AutoTrackCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        if (cloud.usageEvents.isEmpty) return const SizedBox.shrink();
        final now = DateTime.now();
        final spans = buildSpans(cloud.usageEvents, now);
        final d = usageOn(spans, dayOf(now));
        final live = spans.any((s) => s.live);
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Panel(
            onTap: () => openAutoTrack(context),
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(color: p.success.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.auto_mode_rounded, color: p.success, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('$trackedApp • otomatik', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    if (live) ...[const SizedBox(width: 8), Tag('şu an açık', color: p.success)],
                  ]),
                  const SizedBox(height: 2),
                  Text(
                    d.sessions == 0
                        ? 'Bugün henüz çalışma yok'
                        : 'Bugün ${fmtMinutes(d.minutes)} • ${d.sessions} oturum • ${fmtClockHm(d.first!)}\'den beri',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ]),
          ),
        );
      },
    );
  }
}
