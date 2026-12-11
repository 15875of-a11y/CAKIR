import 'package:material_ui/material_ui.dart';

import '../../cloud/admin_data.dart';
import '../../cloud/admin_source.dart';
import '../../theme.dart';
import '../../util.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

/// Komut gönderme sayfası. Gönderildiyse true döner.
Future<bool?> openCommandComposer(BuildContext context, AdminSource source, AdminSnapshot snap, {String? target}) =>
    Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _Composer(source: source, snap: snap, target: target)));

class _Composer extends StatefulWidget {
  const _Composer({required this.source, required this.snap, this.target});
  final AdminSource source;
  final AdminSnapshot snap;
  final String? target;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  String kind = 'task';
  bool everyone = true;
  final Set<String> selected = {};
  final title = TextEditingController();
  final body = TextEditingController();
  int minutes = 50, questions = 40;
  String? subject;
  DateTime? due = today();
  bool important = false;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.target != null) {
      everyone = false;
      selected.add(widget.target!);
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  void _setKind(String k) => setState(() {
        kind = k;
        if (k == 'goal') {
          questions = 500;
          if (title.text.isEmpty) title.text = 'Haftalık soru hedefi';
        } else if (k == 'homework') {
          due = addDays(today(), 3);
          if (questions == 500) questions = 60;
        } else if (k == 'task') {
          due = today();
          if (questions == 500) questions = 40;
        }
        if (k != 'goal' && title.text == 'Haftalık soru hedefi') title.clear();
      });

  Future<void> _send() async {
    final t = title.text.trim();
    if (t.isEmpty) return setState(() => error = 'Başlık yaz.');
    if (!everyone && selected.isEmpty) return setState(() => error = 'En az bir kişi seç.');
    setState(() {
      busy = true;
      error = null;
    });
    CloudCommand make(String? target) => CloudCommand(
          target: target,
          kind: kind,
          title: t,
          body: body.text.trim(),
          minutes: kind == 'task' ? minutes : 0,
          questions: kind == 'message' ? 0 : questions,
          subject: kind == 'task' || kind == 'homework' ? subject : null,
          due: kind == 'task' || kind == 'homework' ? due : null,
          important: important,
        );
    try {
      await widget.source.sendCommands(everyone ? [make(null)] : [for (final id in selected) make(id)]);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = 'Gönderilemedi: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final users = [for (final u in widget.snap.profiles) if (!u.isAdmin && !u.disabled) u];
    final subjects = subjectChoices(context);
    final hint = switch (kind) {
      'task' => 'Kullanıcının o günkü planına görev olarak eklenir. Bitirince süresi ve soru sayısı sana gelir.',
      'homework' => 'Dershane ödevlerine eklenir, teslim gününe kadar günlere bölünür.',
      'goal' => 'Haftalık soru hedefini değiştirir (Bugün ekranındaki sayaç).',
      _ => 'Bugün ekranında kart olarak çıkar; "Tamam" deyince okundu olur.',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Komut gönder')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
            children: [
              const SectionTitle('Tür', padding: EdgeInsets.fromLTRB(4, 8, 4, 10)),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in commandKinds)
                  ChoiceChip(
                    avatar: Icon(commandIcon(k), size: 18),
                    label: Text(commandKindLabels[k]!),
                    selected: kind == k,
                    onSelected: (_) => _setKind(k),
                  ),
              ]),
              const SizedBox(height: 8),
              Text(hint, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4)),
              const SectionTitle('Kime'),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: [
                  SwitchListTile(
                    value: everyone,
                    onChanged: (v) => setState(() => everyone = v),
                    title: const Text('Herkese', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${users.length} kullanıcı • sonradan katılanlar da alır', style: TextStyle(color: p.muted, fontSize: 12)),
                  ),
                  if (!everyone)
                    for (final u in users)
                      CheckboxListTile(
                        value: selected.contains(u.id),
                        onChanged: (v) => setState(() => v == true ? selected.add(u.id) : selected.remove(u.id)),
                        secondary: UserAvatar(profile: u, online: u.onlineAt(widget.snap.now), size: 32),
                        title: Text(u.displayName),
                      ),
                ]),
              ),
              const SectionTitle('İçerik'),
              TextField(
                controller: title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Başlık',
                  hintText: switch (kind) {
                    'task' => 'ör. Paragraf: 40 soru',
                    'homework' => 'ör. Türev fasikülü 1-3. test',
                    'goal' => 'ör. Bu hafta 550 soru',
                    _ => 'ör. Cumartesi deneme var',
                  },
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: body,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: kind == 'message' ? 'Mesaj' : 'Açıklama (isteğe bağlı)'),
              ),
              if (kind == 'task' || kind == 'homework') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: subject,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ders (isteğe bağlı)'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Karışık / belirtme')),
                    for (final (id, name) in subjects) DropdownMenuItem(value: id, child: Text(name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => subject = v),
                ),
              ],
              if (kind != 'message') ...[
                const SizedBox(height: 14),
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Column(children: [
                    Stepper2(
                      label: kind == 'goal' ? 'Haftalık soru' : 'Soru sayısı',
                      value: questions,
                      step: kind == 'goal' ? 25 : 5,
                      max: 5000,
                      onChanged: (v) => setState(() => questions = v),
                    ),
                    if (kind == 'task') Stepper2(label: 'Süre (dk)', value: minutes, step: 5, max: 600, onChanged: (v) => setState(() => minutes = v)),
                  ]),
                ),
              ],
              if (kind == 'task' || kind == 'homework') ...[
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: const Icon(Icons.event_rounded),
                  title: Text(kind == 'homework' ? 'Teslim günü' : 'Hangi gün'),
                  subtitle: Text(due == null ? 'Bugün' : '${fmtDayLong(due!)} • ${relativeDay(due!)}'),
                  onTap: () async {
                    final d = await showDatePicker(context: context, initialDate: due ?? today(), firstDate: today(), lastDate: addDays(today(), 365));
                    if (d != null) setState(() => due = d);
                  },
                ),
              ],
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                value: important,
                onChanged: (v) => setState(() => important = v),
                title: const Text('Önemli'),
                subtitle: Text('Panelde vurgulanır', style: TextStyle(color: p.muted, fontSize: 12)),
              ),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(error!, style: TextStyle(color: p.danger, fontWeight: FontWeight.w600))),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: busy ? null : _send,
                icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
                label: Text(everyone ? 'Herkese gönder' : '${selected.length} kişiye gönder'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
