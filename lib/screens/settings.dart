import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../export_csv.dart';
import '../fx/files.dart' show fileDownload;
import '../theme.dart';
import 'account_panel.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'onboarding.dart' show fieldNames;
import '../routine.dart';
import 'dershane_screen.dart';
import 'routine_screen.dart';
import '../goal.dart' show fmtRank;
import 'goal_screen.dart' show openGoalScreen;
import 'lock_screen.dart' show lockSummary, openLockScreen;
import 'day_hours.dart' show showHourTargetsSheet;
import 'fresh_start.dart' show confirmFreshStart;
import '../state.dart';
import '../week.dart' show WeekState, weekStartName;

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Palette.of(context);
    final st = s.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 40),
            children: [
              const SectionTitle('Profil', padding: EdgeInsets.fromLTRB(4, 8, 4, 12)),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _Item(
                      icon: Icons.person_rounded,
                      title: 'Adın',
                      value: st.name.isEmpty ? 'Belirtilmedi' : st.name,
                      onTap: () async {
                        final v = await _prompt(context, 'Adın', st.name);
                        if (v != null) s.updateSettings((x) => x.name = v.trim());
                      },
                    ),
                    _Item(
                      icon: Icons.flag_rounded,
                      title: 'Hedefim',
                      value: st.goal == null ? 'Bölüm ve sıralama seç' : '${st.goal!.program} • ilk ${fmtRank(st.goal!.rank)}',
                      onTap: () => openGoalScreen(context),
                    ),
                    _Item(
                      icon: Icons.alarm_rounded,
                      title: 'Alarm',
                      value: lockSummary(s),
                      onTap: () => openLockScreen(context),
                    ),
                    _Item(
                      icon: Icons.school_rounded,
                      title: 'Alan',
                      value: fieldNames[st.field] ?? st.field,
                      onTap: () => _pickField(context),
                    ),
                    _Item(
                      icon: Icons.event_rounded,
                      title: 'YKS tarihi',
                      value: '${fmtDate(st.examDate)} • ${daysBetween(today(), st.examDate)} gün',
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: st.examDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2032),
                        );
                        if (d != null) {
                          s.updateSettings((x) => x.examDate = DateTime(d.year, d.month, d.day, 10, 15));
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SectionTitle('Hesap ve bulut'),
              const AccountPanel(),
              const SectionTitle('Haftalık düzen'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _Item(
                      icon: Icons.view_week_rounded,
                      title: 'Okul / dershane / kütüphane programı',
                      value: 'Haftada ${fmtHours(weeklyStudyMinutes(s))} kendi çalışma',
                      onTap: () => openRoutineScreen(context),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.draw_rounded),
                      title: const Text('Pen plotter\'ım var'),
                      subtitle: const Text('Performans/proje ve ödev yazıları Plotter Studio\'ya gönderilir; bekleyen performanslar 100 sayılır'),
                      value: st.hasPlotter,
                      onChanged: (v) => s.updateSettings((x) => x.hasPlotter = v),
                    ),
                    _Item(
                      icon: Icons.edit_note_rounded,
                      title: 'Haftalık soru hedefi',
                      value: '${st.weeklyQuestions} soru • ödevler ve sayaç',
                      onTap: () => openDershaneScreen(context),
                    ),
                    _Item(
                      icon: Icons.date_range_rounded,
                      title: 'Hafta başlangıcı',
                      value: '${weekStartName(s)} • soru sayacı, çizelge, hedefler ve ajanda bu günden sayılır',
                      onTap: () => _pickWeekStart(context, s),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Çalışma saati'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _Item(
                      icon: Icons.timer_outlined,
                      title: 'Günlük saat hedefi',
                      value: '${fmtMinutes(st.dailyMinutes)} • min ${fmtMinutes(s.hourTargets.min)} • max ${fmtMinutes(s.hourTargets.max)}',
                      onTap: () => showHourTargetsSheet(context),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.record_voice_over_rounded),
                      title: const Text('Ne çalışacağımı ben seçerim'),
                      subtitle: Text(
                        st.planMode == 0
                            ? 'Uygulama konu atamaz; gün gün sen seçersin (sesle de). Biriken iş yok.'
                            : 'Kapalı: ÇAKIR otomatik plan dağıtır.',
                      ),
                      value: st.planMode == 0,
                      onChanged: (v) => s.updateSettings((x) => x.planMode = v ? 0 : 1),
                    ),
                    _Item(
                      icon: Icons.rocket_launch_rounded,
                      title: 'Bugünden yeniden başla',
                      value: st.startDate == null
                          ? 'Başlangıç günü yok • verilerin kalır, biriken görevler silinir'
                          : 'Başlangıç ${fmtDate(st.startDate!)} • bugün ${s.programDay}. gün',
                      onTap: () => confirmFreshStart(context),
                    ),
                  ],
                ),
              ),
              if (st.planMode == 1) const SectionTitle('Otomatik plan kuralları'),
              if (st.planMode == 1) Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SliderRow(
                      label: 'Karma çalışma sıklığı',
                      value: st.mixEvery,
                      min: 2,
                      max: 6,
                      step: 1,
                      format: (v) => 'her $v konuda bir',
                      onChanged: (v) => s.updateSettings((x) => x.mixEvery = v),
                    ),
                    _SliderRow(
                      label: 'Plan uzunluğu',
                      value: st.planDays,
                      min: 3,
                      max: 21,
                      step: 1,
                      format: (v) => '$v gün',
                      onChanged: (v) => s.updateSettings((x) => x.planDays = v),
                    ),
                    const SizedBox(height: 6),
                    Text('Deneme günü', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 1; i <= 7; i++)
                          ChoiceChip(
                            label: Text(trWeekdaysShort[i - 1]),
                            selected: st.examWeekday == i,
                            onSelected: (_) => s.updateSettings((x) => x.examWeekday = i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Değişiklikler "Planı yenile" dediğinde uygulanır.',
                      style: TextStyle(color: p.faint, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Görünüm'),
              Panel(
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Koyu'), icon: Icon(Icons.dark_mode_rounded, size: 18)),
                      ButtonSegment(value: 1, label: Text('Açık'), icon: Icon(Icons.light_mode_rounded, size: 18)),
                      ButtonSegment(value: 2, label: Text('Sistem'), icon: Icon(Icons.phone_iphone_rounded, size: 18)),
                    ],
                    selected: {st.themeMode},
                    onSelectionChanged: (v) => s.updateSettings((x) => x.themeMode = v.first),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Renk teması', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < Palette.schemes.length; i++)
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => s.updateSettings((x) => x.colorScheme = i),
                            child: Container(
                              width: 92,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: Palette.schemes[i].$4,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: st.colorScheme == i ? Palette.schemes[i].$2 : p.border,
                                  width: st.colorScheme == i ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: Palette.schemes[i].$2,
                                    child: st.colorScheme == i
                                        ? const Icon(Icons.check_rounded, size: 16, color: Color(0xFF111111))
                                        : null,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    Palette.schemes[i].$1,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Panel(
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'tablet', label: Text('Tablet (yatay)'), icon: Icon(Icons.tablet_mac_rounded, size: 18)),
                      ButtonSegment(value: 'phone', label: Text('Telefon'), icon: Icon(Icons.phone_iphone_rounded, size: 18)),
                    ],
                    selected: {s.deviceMode ?? 'phone'},
                    onSelectionChanged: (v) => s.setDeviceMode(v.first),
                  ),
                ),
              ),
              if (s.deviceMode != 'tablet') ...[
                const SizedBox(height: 10),
                Panel(
                  padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(Icons.screen_rotation_rounded, color: p.accent),
                    title: const Text('Yan çevirince yatay düzen', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Telefonu yatay tutunca menü sola geçer, ekran genişler; kronometre menünün en üstünde.', style: TextStyle(color: p.muted, fontSize: 12.5)),
                    value: s.landscapeLayout,
                    onChanged: s.setLandscapeLayout,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.motion_photos_off_rounded, color: p.accent),
                  title: const Text('Animasyonları azalt', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Konfeti, sayaç akışı ve sayfa geçişleri kapanır; kutlama kartı yalnız görünür. Pil tasarrufu.', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  value: s.calmMotion,
                  onChanged: s.setCalmMotion,
                ),
              ),
              const SectionTitle('Konu listesi'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _Item(
                      icon: Icons.upload_file_rounded,
                      title: 'Konu ekle (CSV / Excel)',
                      value: 'Excel\'den kopyala-yapıştır',
                      onTap: () => _importCsv(context),
                    ),
                    if (s.customCurriculum)
                      _Item(
                        icon: Icons.restore_rounded,
                        title: 'Varsayılan listeye dön',
                        value: 'Eklediğin konular silinir',
                        onTap: () async {
                          if (await _confirm(context, 'Varsayılan konu listesine dönülsün mü?')) {
                            s.restoreBuiltinCurriculum();
                          }
                        },
                      ),
                  ],
                ),
              ),
              const SectionTitle('Veri'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _Item(
                      icon: Icons.copy_all_rounded,
                      title: 'Yedeği kopyala',
                      value: 'Notlar\'a ya da kendine mesaj olarak yapıştır',
                      onTap: () async {
                        final text = s.exportBackup();
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) toast(context, 'Yedek panoya kopyalandı (${(text.length / 1024).toStringAsFixed(0)} KB)');
                      },
                    ),
                    _Item(
                      icon: Icons.download_rounded,
                      title: 'Yedeği dosya olarak indir',
                      value: 'JSON dosyası: Dosyalar\'a kaydet ya da Drive\'a at',
                      onTap: () async {
                        final text = s.exportBackup();
                        final ok = await fileDownload(Uint8List.fromList(utf8.encode(text)), 'cakir-yedek-${fileStamp()}.json');
                        if (!ok) await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) toast(context, ok ? 'Yedek dosyası hazır' : 'Dosya açılamadı; yedek panoya kopyalandı');
                      },
                    ),
                    _Item(
                      icon: Icons.table_view_rounded,
                      title: 'Kayıtları Excel\'e aktar (CSV)',
                      value: 'Tarih, süre, ders, konu, soru, doğru, yanlış',
                      onTap: () async {
                        final ok = await fileDownload(Uint8List.fromList(utf8.encode(logsCsv(s))), 'cakir-kayitlar-${fileStamp()}.csv');
                        if (context.mounted) toast(context, ok ? '${s.logs.length} kayıt CSV olarak hazır' : 'Dosya açılamadı');
                      },
                    ),
                    _Item(
                      icon: Icons.settings_backup_restore_rounded,
                      title: 'Yedekten geri yükle',
                      value: 'Yedek metnini yapıştır ya da dosyasını seç',
                      onTap: () => _restore(context),
                    ),
                    _Item(
                      icon: Icons.delete_forever_rounded,
                      title: 'Tüm verileri sıfırla',
                      value: 'İlerleme, plan ve denemeler silinir',
                      danger: true,
                      onTap: () async {
                        if (await _confirm(context, 'Tüm veriler silinsin mi? Bu geri alınamaz.')) {
                          s.resetAll();
                          if (context.mounted) toast(context, 'Sıfırlandı');
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Center(
                child: Column(
                  children: [
                    Text('ÇAKIR',
                        style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, letterSpacing: 5)),
                    const SizedBox(height: 4),
                    Text('v0.1 • Veriler yalnızca bu cihazda saklanır',
                        style: TextStyle(color: p.faint, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      'Konu listesi Maarif Modeli programlarından derlenmiş taslaktır;\n'
                      'ÖSYM 2028 kapsamını açıklayınca güncellenmelidir.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.faint, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickField(BuildContext context) async {
    final s = AppScope.read(context);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in fieldNames.entries)
              ListTile(
                title: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: s.settings.field == e.key
                    ? Icon(Icons.check_rounded, color: Palette.of(ctx).accent)
                    : null,
                onTap: () {
                  s.updateSettings((x) => x.field = e.key);
                  Navigator.pop(ctx);
                },
              ),
            const SizedBox(height: 12),
          ],
        )),
      ),
    );
  }

  Future<void> _importCsv(BuildContext context) async {
    final s = AppScope.read(context);
    final p = Palette.of(context);
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Konu ekle'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Excel\'de şu sütunları doldur, satırları kopyalayıp buraya yapıştır:',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: p.cardHi, borderRadius: BorderRadius.circular(10)),
                child: const SelectableText(
                  'Sınav | Ders | Sınıf | Ünite | Konu | Kod | Dk | Soru\n'
                  'TYT | Matematik | 9 | Sayılar | Üslü İfadeler | 9.1.3 | 60 | 40',
                  style: TextStyle(fontSize: 12, fontFamily: 'monospace'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(hintText: 'Yapıştır…'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('İçe aktar')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      final n = s.importTopicsCsv(ctrl.text);
      toast(context, n == 0 ? 'Yeni konu bulunamadı' : '$n konu eklendi');
    }
  }

  Future<void> _restore(BuildContext context) async {
    final s = AppScope.read(context);
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final info = backupSummary(ctrl.text);
          return AlertDialog(
            scrollable: true,
            title: const Text('Yedekten geri yükle'),
            content: SizedBox(
              width: 520,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: ctrl,
                  minLines: 6,
                  maxLines: 12,
                  onChanged: (_) => setD(() {}),
                  decoration: const InputDecoration(hintText: 'Yedek metnini yapıştır…'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    try {
                      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json', 'txt']);
                      if (files.isEmpty) return;
                      ctrl.text = utf8.decode(await files.first.readAsBytes(), allowMalformed: true);
                      setD(() {});
                    } catch (_) {}
                  },
                  icon: const Icon(Icons.file_open_rounded),
                  label: const Text('Yedek dosyası seç'),
                ),
                if (ctrl.text.trim().isNotEmpty)
                  Text(info ?? 'Bu metin bir ÇAKIR yedeği gibi görünmüyor.',
                      style: TextStyle(color: info == null ? Palette.of(ctx).danger : Palette.of(ctx).success, fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Text('Geri yüklemeden önce şu anki verin saklanır; beğenmezsen "Geri al" ile dönersin.',
                    style: TextStyle(color: Palette.of(ctx).muted, fontSize: 12.5)),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
              FilledButton(onPressed: info == null ? null : () => Navigator.pop(ctx, true), child: const Text('Geri yükle')),
            ],
          );
        },
      ),
    );
    if (ok == true && context.mounted) {
      final before = s.exportBackup();
      try {
        s.importBackup(ctrl.text);
        toast(context, 'Yedek geri yüklendi', action: 'Geri al', onAction: () => s.importBackup(before));
      } catch (e) {
        toast(context, 'Yüklenemedi: ${e is FormatException ? e.message : 'geçersiz metin'}');
      }
    }
  }
}

Future<String?> _prompt(BuildContext context, String title, String initial) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: TextField(controller: ctrl, autofocus: true),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Kaydet')),
      ],
    ),
  );
}

Future<bool> _confirm(BuildContext context, String msg) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Evet')),
      ],
    ),
  );
  return r == true;
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = danger ? p.danger : p.text;
    return ListTile(
      onTap: onTap,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: (danger ? p.danger : p.accent).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 19, color: danger ? p.danger : p.accent),
      ),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: c)),
      subtitle: Text(value, style: TextStyle(color: p.muted, fontSize: 12.5)),
      trailing: Icon(Icons.chevron_right_rounded, color: p.faint),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.format,
    required this.onChanged,
  });

  final String label;
  final int value, min, max, step;
  final String Function(int) format;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13)),
            const Spacer(),
            Text(format(value), style: const TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: (max - min) ~/ step,
          onChanged: (v) => onChanged(v.round()),
        ),
      ],
    );
  }
}

/// Hafta hangi gün başlasın (dershane ödevleri cumartesiden dönüyorsa Cumartesi).
Future<void> _pickWeekStart(BuildContext context, AppState s) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Hafta hangi gün başlasın?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              'Haftalık soru sayacı, dershane çizelgesi, haftalık hedefler ve ajanda haftası bu günden sayılır. '
              'Eski haftaların yeni haftalara taşınır.',
              style: TextStyle(color: Palette.of(c).muted, fontSize: 12.5, height: 1.35),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var d = 1; d <= 7; d++)
                ChoiceChip(
                  label: Text(trWeekdays[d - 1]),
                  selected: s.settings.planDay == d,
                  onSelected: (_) {
                    s.setWeekStartDay(d);
                    Navigator.pop(c);
                    toast(context, 'Hafta artık ${trWeekdays[d - 1]} başlıyor');
                  },
                ),
            ]),
          ])),
        ),
      ),
    );
