import 'package:material_ui/material_ui.dart';

import '../cloud/cloud.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Giriş / kayıt ekranı (bulut bağlıyken açılır).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool register = false;
  bool busy = false;
  bool hide = true;
  String? error, info = cloud.linkError;
  final name = TextEditingController();
  final email = TextEditingController();
  final pass = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final e = email.text.trim(), pw = pass.text;
    if (!e.contains('@')) return setState(() => error = 'Geçerli bir e-posta yaz.');
    if (pw.length < 6) return setState(() => error = 'Şifre en az 6 karakter olmalı.');
    if (register && name.text.trim().isEmpty) return setState(() => error = 'Adını yaz.');
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      if (register) {
        final ok = await cloud.signUp(name.text, e, pw);
        if (!ok && mounted) {
          setState(() {
            info = 'Kayıt oldu. E-postana gelen onay linkine tıkla, sonra buradan giriş yap.';
            register = false;
          });
        }
      } else {
        await cloud.signIn(e, pw);
      }
    } catch (x) {
      if (mounted) setState(() => error = cloudError(x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _forgot() async {
    final e = email.text.trim();
    if (!e.contains('@')) return setState(() => error = 'Önce e-postanı yaz.');
    try {
      await cloud.resetPassword(e);
      setState(() => info = 'Şifre sıfırlama linki e-postana gönderildi.');
    } catch (x) {
      setState(() => error = cloudError(x));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 40, 22, 30),
              shrinkWrap: true,
              children: [
                Text('ÇAKIR', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 6, color: p.accent)),
                const SizedBox(height: 6),
                Text(register ? 'Hesap oluştur' : 'Giriş yap', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 22),
                Panel(
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (register) ...[
                          TextField(
                            controller: name,
                            textCapitalization: TextCapitalization.words,
                            autofillHints: const [AutofillHints.name],
                            decoration: const InputDecoration(labelText: 'Adın Soyadın', prefixIcon: Icon(Icons.person_rounded)),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: 'E-posta', prefixIcon: Icon(Icons.mail_rounded)),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: pass,
                          obscureText: hide,
                          autofillHints: [register ? AutofillHints.newPassword : AutofillHints.password],
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Şifre',
                            prefixIcon: const Icon(Icons.lock_rounded),
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => hide = !hide),
                              icon: Icon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                            ),
                          ),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 12),
                          Text(error!, style: TextStyle(color: p.danger, fontWeight: FontWeight.w600)),
                        ],
                        if (info != null) ...[
                          const SizedBox(height: 12),
                          Text(info!, style: TextStyle(color: p.success, fontWeight: FontWeight.w600)),
                        ],
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: busy ? null : _submit,
                          child: busy
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                              : Text(register ? 'Kayıt ol' : 'Giriş yap'),
                        ),
                        if (!register)
                          TextButton(onPressed: busy ? null : _forgot, child: const Text('Şifremi unuttum')),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            register = !register;
                            error = null;
                            info = null;
                          }),
                  child: Text(register ? 'Zaten hesabın var mı? Giriş yap' : 'Hesabın yok mu? Kayıt ol'),
                ),
                const SizedBox(height: 10),
                Text(
                  'Çalışma verilerin telefonunda kalır. Buluta sadece giriş saatlerin, uygulamada geçen süre, '
                  'bitirdiğin görevler ve haftalık soru/süre özetin gider; yöneticin bunları görebilir.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 12, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hesap yönetici tarafından donduruldu.
class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_person_rounded, size: 54, color: p.danger),
              const SizedBox(height: 14),
              Text('Hesabın donduruldu', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('Yöneticinle konuş. Açıldığında buradan devam edebilirsin.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: () async {
                  await cloud.refreshProfile();
                },
                child: const Text('Tekrar dene'),
              ),
              TextButton(onPressed: cloud.signOut, child: const Text('Çıkış yap')),
            ],
          ),
        ),
      ),
    );
  }
}


/// E-postadaki şifre sıfırlama linkiyle gelince: yeni şifreyi belirle.
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, this.standalone = false});

  /// Ayarlardan açıldı: kaydedince geri döner.
  final bool standalone;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final a = TextEditingController(), b = TextEditingController();
  bool busy = false, hide = true;
  String? error;

  @override
  void dispose() {
    a.dispose();
    b.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (a.text.length < 6) return setState(() => error = 'Şifre en az 6 karakter olmalı.');
    if (a.text != b.text) return setState(() => error = 'İki şifre aynı değil.');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await cloud.setNewPassword(a.text);
      if (widget.standalone && mounted) {
        Navigator.pop(context);
        toast(context, 'Şifren değişti. Bundan sonra bununla giriş yap.');
      }
    } catch (x) {
      if (mounted) setState(() => error = cloudError(x));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    InputDecoration dec(String l) => InputDecoration(
          labelText: l,
          suffixIcon: IconButton(
            icon: Icon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
            onPressed: () => setState(() => hide = !hide),
          ),
        );
    return Scaffold(
      appBar: widget.standalone ? AppBar(title: const Text('Şifreyi değiştir')) : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 40, 22, 30),
              shrinkWrap: true,
              children: [
                Text('ÇAKIR', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 6, color: p.accent)),
                const SizedBox(height: 6),
                Text('Yeni şifreni belirle', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(cloud.user?.email ?? '', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                const SizedBox(height: 18),
                Panel(
                  child: AutofillGroup(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TextField(controller: a, obscureText: hide, autofillHints: const [AutofillHints.newPassword], decoration: dec('Yeni şifre')),
                      const SizedBox(height: 12),
                      TextField(
                        controller: b,
                        obscureText: hide,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: dec('Yeni şifre (tekrar)'),
                        onSubmitted: (_) => _save(),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 10),
                        Text(error!, style: TextStyle(color: p.danger, fontWeight: FontWeight.w600)),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: busy ? null : _save,
                        child: Text(busy ? 'Kaydediliyor…' : 'Şifreyi kaydet ve gir'),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
