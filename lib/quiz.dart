// Konu testi: kontrol listesindeki her madde için ÖSYM tarzı sorular (Gemini üretir).
// Çözdüklerine göre maddeler kendiliğinden işaretlenir; konunun yüzdesi ve seviyesi buna göre ayarlanır.

import 'dart:convert';

import 'models.dart';

class QuizQuestion {
  QuizQuestion({required this.item, required this.text, required this.options, required this.answer, this.explain = '', this.level = 'orta'});

  /// Kontrol listesindeki madde sırası (0'dan).
  final int item;
  final String text;
  final List<String> options; // 5 şık, harfsiz
  final int answer; // 0..4
  final String explain;
  final String level; // kolay / orta / zor

  Map<String, dynamic> toJson() => {'m': item + 1, 'soru': text, 'siklar': options, 'cevap': 'ABCDE'[answer], 'aciklama': explain, 'zorluk': level};
}

/// Testin istemi. [items]: kontrol listesi; [only]: sadece bir madde ölçülecekse onun sırası.
String quizPrompt(Topic t, List<String> items, {int? only, bool forPaste = false}) {
  final list = [for (var i = 0; i < items.length; i++) '${i + 1}. ${items[i]}'].join('\n');
  final kz = t.outcomes.isEmpty ? '' : '\nÖğretim programı kazanımları:\n${[for (final k in t.outcomes) '- ${k.text}'].join('\n')}\n';
  final per = only != null ? 'Yalnızca ${only + 1}. madde için 4 soru yaz (1 kolay, 2 orta, 1 zor).' : 'Her madde için 2 soru yaz (biri orta, biri zor; ilk maddede biri kolay olabilir).';
  return '''Sen deneyimli bir YKS öğretmenisin. Bir öğrencinin aşağıdaki konuyu ne kadar bildiğini ölçmek için ÖSYM tarzında, özgün çoktan seçmeli sorular hazırla.

Sınav ve ders: ${t.subject.fullName}
Sınıf / ünite: ${t.unit.gradeLabel} • ${t.unit.name}
Konu: ${t.name}
$kz
Ölçülecek maddeler (öğrenci bunları "yapabiliyorum" diyebilmeli):
$list

$per
Kurallar:
- Her soru gerçekten o maddedeki beceriyi ölçsün; ezber değil, uygulama olsun. Sayısal derslerde işlem gerektirsin.
- 5 şık (A–E), tek doğru cevap. Çeldiriciler öğrencilerin sık yaptığı hatalardan gelsin.
- Önce soruyu kendin çöz, cevabın doğru ve tek olduğundan emin ol.
- Şekil gerektiren soru yazma; gerekiyorsa şekli sözle tarif et. Formüllerde ², √, π, ° gibi semboller kullanabilirsin, LaTeX kullanma.
- "aciklama": doğru cevabın kısa, anlaşılır çözümü (en çok 3 cümle).
- Dil: Türkçe, açık ve kısa.

${forPaste ? 'Cevabı yalnızca bir ```json kod bloğu içinde ver.' : 'Yalnızca JSON döndür.'} Biçim:
{"sorular": [{"m": 1, "zorluk": "orta", "soru": "...", "siklar": ["...", "...", "...", "...", "..."], "cevap": "C", "aciklama": "..."}]}
"m": sorunun ölçtüğü maddenin numarası.''';
}

/// Gemini cevabını sorulara çevirir. Bozuk sorular atlanır.
List<QuizQuestion> parseQuiz(String text, int itemCount) {
  var t = text.trim();
  final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(t);
  if (fence != null) t = fence.group(1)!.trim();
  final a = t.indexOf(RegExp(r'[\[{]'));
  final b = t.lastIndexOf(RegExp(r'[\]}]'));
  if (a < 0 || b <= a) return const [];
  t = t.substring(a, b + 1);
  Object? j;
  try {
    j = jsonDecode(t);
  } catch (_) {
    try {
      j = jsonDecode(t.replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!));
    } catch (_) {
      return const [];
    }
  }
  final raw = j is Map ? (j['sorular'] ?? j['questions'] ?? const []) : j;
  if (raw is! List) return const [];
  final out = <QuizQuestion>[];
  for (final q in raw) {
    if (q is! Map) continue;
    final text = '${q['soru'] ?? q['question'] ?? ''}'.trim();
    final opts = [
      for (final o in (q['siklar'] ?? q['options'] ?? const []) as List) '$o'.trim().replaceFirst(RegExp(r'^[A-Ea-e]\s*[).:-]\s*'), ''),
    ];
    if (text.isEmpty || opts.length < 4 || opts.length > 5) continue;
    final ans = '${q['cevap'] ?? q['answer'] ?? ''}'.trim().toUpperCase();
    final ai = ans.isEmpty ? -1 : 'ABCDE'.indexOf(ans[0]);
    if (ai < 0 || ai >= opts.length) continue;
    var m = (q['m'] is num ? (q['m'] as num).toInt() : int.tryParse('${q['m']}') ?? 1) - 1;
    if (m < 0 || m >= itemCount) m = 0;
    out.add(QuizQuestion(
      item: m,
      text: text,
      options: opts,
      answer: ai,
      explain: '${q['aciklama'] ?? q['explanation'] ?? ''}'.trim(),
      level: '${q['zorluk'] ?? 'orta'}'.trim().toLowerCase(),
    ));
  }
  return out;
}

/// Bir test oturumunun sonucu: madde → (doğru, sorulan).
Map<int, ({int correct, int asked})> quizResult(List<QuizQuestion> qs, Map<int, int?> answers) {
  final out = <int, ({int correct, int asked})>{};
  for (var i = 0; i < qs.length; i++) {
    if (!answers.containsKey(i)) continue; // görülmeyen soru sayılmaz
    final q = qs[i];
    final r = out[q.item] ?? (correct: 0, asked: 0);
    out[q.item] = (correct: r.correct + (answers[i] == q.answer ? 1 : 0), asked: r.asked + 1);
  }
  return out;
}

/// Maddenin yeni puanı (0–1): yeni sonuç ağır basar, eski sonuç tamamen silinmez.
/// Zor soruyu doğru yapmak biraz daha fazla sayılır; yalnızca kolayı yapmak tam puan vermez.
double blendItemScore(double? old, int correct, int asked) {
  final now = asked == 0 ? 0.0 : correct / asked;
  if (old == null) return now;
  return (old * 0.35 + now * 0.65).clamp(0.0, 1.0);
}

/// Madde "yapabiliyorum" sayılır mı?
bool itemMastered(double score) => score >= 0.75;

/// Yüzdeden seviye (0–4).
int levelFromMastery(double m) => m >= .85 ? 4 : m >= .65 ? 3 : m >= .45 ? 2 : m >= .2 ? 1 : 0;
