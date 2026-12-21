import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

const fieldNames = {
  'SAY': 'Sayısal',
  'EA': 'Eşit Ağırlık',
  'SÖZ': 'Sözel',
  'DİL': 'Dil',
};

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final name = TextEditingController();
  String field = 'SAY';
  DateTime examDate = DateTime(2028, 6, 17, 10, 15);
  int daily = 240;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final days = daysBetween(today(), examDate);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 36, 22, 28),
              children: [
                Text(
                  'ÇAKIR',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'YKS yolculuğun\ntek ekranda.',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(height: 1.1),
                ),
                const SizedBox(height: 12),
                Text(
                  'Geri sayım, Maarif konu ağacı, karma çalışma planı ve deneme netlerin. '
                  'Birkaç bilgi ver, planını hemen kuralım.',
                  style: TextStyle(color: p.muted, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: 30),
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Adın (isteğe bağlı)'),
                ),
                const SectionTitle('Alanın'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in fieldNames.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: field == e.key,
                        onSelected: (_) => setState(() => field = e.key),
                      ),
                  ],
                ),
                const SectionTitle('Sınav tarihi'),
                Panel(
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: examDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2032),
                    );
                    if (d != null) setState(() => examDate = DateTime(d.year, d.month, d.day, 10, 15));
                  },
                  child: Row(
                    children: [
                      Icon(Icons.event_rounded, color: p.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fmtDate(examDate),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            Text('$days gün kaldı • ÖSYM tarihi açıklayınca güncelle',
                                style: TextStyle(color: p.muted, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      Icon(Icons.edit_rounded, size: 18, color: p.muted),
                    ],
                  ),
                ),
                const SectionTitle('Günlük çalışma süren'),
                Panel(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text(fmtMinutes(daily),
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          const Spacer(),
                          Text('okul dışı', style: TextStyle(color: p.muted)),
                        ],
                      ),
                      Slider(
                        value: daily.toDouble(),
                        min: 60,
                        max: 600,
                        divisions: 18,
                        onChanged: (v) => setState(() => daily = v.round()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                FilledButton(
                  onPressed: () {
                    final s = AppScope.read(context);
                    s.updateSettings((st) {
                      st
                        ..name = name.text.trim()
                        ..field = field
                        ..examDate = examDate
                        ..dailyMinutes = daily
                        ..startDate = today()
                        ..onboarded = true;
                    });
                    if (!s.selfPlan) s.generatePlan();
                  },
                  child: const Text('Planımı oluştur'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Hepsini sonra Ayarlar\'dan değiştirebilirsin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.faint, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
