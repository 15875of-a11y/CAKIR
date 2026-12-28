import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../cloud/cloud.dart';
import '../fx/update.dart';
import 'common.dart';

/// Yenile: buluttan son verileri çeker (öbür cihazda eklediklerin gelir) ve
/// yeni sürüm yayındaysa uygulamayı onunla yeniden açar.
class RefreshButton extends StatefulWidget {
  const RefreshButton({super.key, this.size = 22});
  final double size;

  @override
  State<RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<RefreshButton> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool busy = false;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (busy) return;
    HapticFeedback.lightImpact();
    setState(() => busy = true);
    _spin.repeat();
    String msg;
    try {
      var synced = false;
      if (cloud.initialized && cloud.signedIn) {
        await cloud.sync();
        synced = cloud.lastSync != null && DateTime.now().difference(cloud.lastSync!).inSeconds < 30;
      }
      if (await checkWebUpdate()) return; // sayfa yeni sürümle yeniden açılıyor
      msg = !cloud.signedIn
          ? 'Uygulama güncel. (Giriş yapmadığın için bulut eşitlemesi yok.)'
          : (synced ? 'Yenilendi: veriler eşitlendi, uygulama güncel.' : 'Eşitlenemedi, internetini kontrol et. Uygulama güncel.');
    } catch (_) {
      msg = 'Yenilenemedi, internetini kontrol et.';
    }
    if (!mounted) return;
    _spin.stop();
    _spin.reset();
    setState(() => busy = false);
    toast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Yenile (verileri eşitle, yeni sürümü yükle)',
      visualDensity: VisualDensity.compact,
      onPressed: _run,
      icon: RotationTransition(turns: _spin, child: Icon(Icons.refresh_rounded, size: widget.size)),
    );
  }
}
