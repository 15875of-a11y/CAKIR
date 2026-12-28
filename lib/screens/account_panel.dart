import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../cloud/admin_source.dart';
import '../cloud/cloud.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'admin/admin_screen.dart';
import 'auto_track_screen.dart';
import 'auth_screen.dart' show NewPasswordScreen;
import '../cloud/app_usage.dart' show trackedApp;

/// Ayarlar → Hesap ve bulut.
class AccountPanel extends StatelessWidget {
  const AccountPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final me = cloud.me;
        return Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              if (!cloud.configured) ...[
                ListTile(
                  leading: const Icon(Icons.cloud_off_rounded),
                  title: const Text('Bulut bağlı değil'),
                  subtitle: Text(
                    'Veriler sadece bu cihazda. Hesap ve admin paneli için Supabase bağla.',
                    style: TextStyle(color: p.muted, fontSize: 12.5),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.link_rounded),
                  title: const Text('Bulut bağlantısı'),
                  subtitle: Text('Supabase proje adresi ve anahtarı', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _configure(context),
                ),
                ListTile(
                  leading: Icon(Icons.admin_panel_settings_rounded, color: p.accent),
                  title: const Text('Admin paneli (önizleme)'),
                  subtitle: Text('Örnek kullanıcılarla nasıl göründüğüne bak', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openAdminPanel(context, DemoAdminSource()),
                ),
              ] else if (cloud.initError != null) ...[
                ListTile(
                  leading: Icon(Icons.error_rounded, color: p.danger),
                  title: const Text('Buluta bağlanılamadı'),
                  subtitle: Text(cloud.initError!, style: TextStyle(color: p.muted, fontSize: 12)),
                ),
                ListTile(leading: const Icon(Icons.link_rounded), title: const Text('Bulut bağlantısı'), onTap: () => _configure(context)),
              ] else ...[
                ListTile(
                  leading: Icon(Icons.account_circle_rounded, color: p.accent),
                  title: Text(me?.displayName ?? cloud.user?.email ?? 'Hesap'),
                  subtitle: Text(
                    '${cloud.user?.email ?? ''}${cloud.isAdmin ? ' • Admin' : ''}',
                    style: TextStyle(color: p.muted, fontSize: 12.5),
                  ),
                ),
                if (cloud.isAdmin)
                  ListTile(
                    leading: Icon(Icons.admin_panel_settings_rounded, color: p.accent),
                    title: const Text('Admin paneli'),
                    subtitle: Text('Kullanıcılar, girişler, süreler, komutlar', style: TextStyle(color: p.muted, fontSize: 12.5)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => openAdminPanel(context, cloud.adminSource()),
                  ),
                ListTile(
                  leading: Icon(Icons.auto_mode_rounded, color: p.success),
                  title: const Text('Otomatik çalışma takibi'),
                  subtitle: Text(
                    '$trackedApp açılış-kapanışından süre, giriş-çıkış ve aralar',
                    style: TextStyle(color: p.muted, fontSize: 12.5),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openAutoTrack(context),
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_upload_rounded),
                  title: const Text('Şimdi eşitle'),
                  subtitle: Text(
                    'Tablet ve telefon aynı hesapla otomatik eşitlenir'
                    '${cloud.lastSync == null ? '' : ' • son ${fmtTime(cloud.lastSync!)}'}',
                    style: TextStyle(color: p.muted, fontSize: 12.5),
                  ),
                  onTap: () async {
                    await cloud.sync();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(cloud.lastSync != null ? 'Eşitlendi.' : 'Eşitlenemedi, internetini kontrol et.')),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_download_rounded),
                  title: const Text('Buluttan geri yükle'),
                  subtitle: Text('Yeni telefona geçince', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  onTap: () => _restore(context),
                ),
                ListTile(
                  leading: const Icon(Icons.password_rounded),
                  title: const Text('Şifreyi değiştir'),
                  subtitle: Text('Şifreni unuttuysan giriş yapmışken buradan yenile', style: TextStyle(color: p.muted, fontSize: 12.5)),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewPasswordScreen(standalone: true))),
                ),
                ListTile(
                  leading: Icon(Icons.logout_rounded, color: p.danger),
                  title: Text('Çıkış yap', style: TextStyle(color: p.danger)),
                  onTap: () async {
                    await cloud.uploadBackup();
                    await cloud.signOut();
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    'Yöneticin giriş saatlerini, uygulamada geçen süreni, bitirdiğin görevleri, haftalık soru/süre özetini ve otomatik takip sürelerini görebilir. '
                    'Yedeğini sadece sen görürsün.',
                    style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.4),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  static String fmtTime(DateTime t) => '${fmtDateShort(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _restore(BuildContext context) async {
    final d = await cloud.backupDate();
    if (!context.mounted) return;
    if (d == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bulutta yedek yok.')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Buluttan geri yüklensin mi?'),
        content: Text('${fmtTime(d)} tarihli yedek bu cihazdaki verilerin yerine geçer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Geri yükle')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await cloud.restoreBackup();
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Geri yüklendi.')));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _configure(BuildContext context) async {
    final url = TextEditingController(text: cloud.url);
    final key = TextEditingController(text: cloud.anonKey);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bulut bağlantısı'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Supabase → Project Settings → API (Data API) sayfasındaki bilgiler.'),
              const SizedBox(height: 12),
              TextField(
                controller: url,
                decoration: const InputDecoration(labelText: 'Project URL', hintText: 'https://xxxx.supabase.co'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: key,
                decoration: const InputDecoration(labelText: 'Publishable / anon key'),
                maxLines: 3,
                minLines: 1,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
        ],
      ),
    );
    if (ok != true) return;
    await cloud.saveConfig(url.text, key.text);
    HapticFeedback.mediumImpact();
    if (context.mounted) {
      showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Kaydedildi'),
          content: const Text('Uygulamayı kapatıp yeniden aç (web\'de sayfayı yenile). Açılınca giriş ekranı gelir.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))],
        ),
      );
    }
  }
}
