// Soru çözüm bölümü: Gemini'ye verilecek istem, gelen çözüm metninin ayrıştırılması
// ve sesli okunacak metnin doğal Türkçeye çevrilmesi ("|AB|²" → "abe kare").

class SolStep {
  SolStep(this.screen, this.say);
  final String screen; // ekranda yazan kısa ifade / formül
  final String say; // sesli okunan cümle
}

class Solution {
  Solution({this.answer = '', List<SolStep>? steps, this.rule = '', this.topic = ''}) : steps = steps ?? [];
  String answer;
  final List<SolStep> steps;
  String rule;
  String topic;
  bool get ok => steps.isNotEmpty;
}

/// Tüm sayfa / dosya için istem. [n]: bulunan soru sayısı.
String solvePrompt(int n, {int? only}) {
  final which = only != null
      ? 'Ekteki görselde tek bir soru var. Bu soru $only numaralı soru olsun.'
      : 'Ekteki dosyada $n soru var. Soruları soldan sağa, yukarıdan aşağıya 1\'den $n\'e kadar numaralandır '
          '(iki sütunluysa önce sol sütun, sonra sağ sütun).';
  final num = only ?? 1;
  return '''$which
Her soruyu sakin, sabırlı bir öğretmen gibi adım adım çöz. Cevabı aşağıdaki biçimde, başka hiçbir şey eklemeden yaz:

SORU $num
KONU: <dersi ve konusu, örn. TYT Geometri • Dik üçgen>
CEVAP: <şık harfi>
ADIM: <ekranda yazacak kısa ifade veya formül> | <sesli okunacak doğal Türkçe cümle>
ADIM: ... | ...
KURAL: <akılda kalacak tek cümle>

Kurallar:
- 3 ile 7 adım yaz. Önce neyin sorulduğunu, sonra çözüm fikrini, sonra hesabı söyle.
- Sesli kısımda sembol kullanma, konuşur gibi yaz: |AB| yerine "abe", x² yerine "iks kare", √ yerine "karekök", = yerine "eşittir".
- Harfleri bitişik ve doğal oku: AB → abe, BC → bece, ABC üçgeni → abece üçgeni.
- Kısa cümleler kur, her adımda tek fikir olsun. Acele etme.
- Her soru "SORU <numara>" satırıyla başlasın.''';
}

String _clean(String s) => s.replaceAll(RegExp(r'\*\*|__|`|^#+\s*', multiLine: true), '').trim();

/// Gemini'den gelen metni sorulara ayırır: numara → çözüm.
Map<int, Solution> parseSolutions(String text) {
  final t = _clean(text);
  final out = <int, Solution>{};
  final heads = RegExp(r'^\s*(?:soru|SORU|Soru)\s*(\d+)\s*[:.)-]?\s*$', multiLine: true).allMatches(t).toList();
  if (heads.isEmpty) {
    final one = _parseOne(t);
    if (one.ok) out[1] = one;
    return out;
  }
  for (var i = 0; i < heads.length; i++) {
    final a = heads[i].end;
    final b = i + 1 < heads.length ? heads[i + 1].start : t.length;
    final sol = _parseOne(t.substring(a, b));
    if (sol.ok) out[int.parse(heads[i].group(1)!)] = sol;
  }
  return out;
}

Solution _parseOne(String block) {
  final s = Solution();
  for (final raw in block.split('\n')) {
    final line = raw.trim().replaceFirst(RegExp(r'^(?:[-•*]|\d+[.)])\s*'), '');
    if (line.isEmpty) continue;
    final m = RegExp(r'^(konu|cevap|adım|adim|kural)\s*\d*\s*[:.)-]\s*(.*)$', caseSensitive: false).firstMatch(line);
    if (m == null) continue;
    final key = m.group(1)!.toLowerCase();
    final val = m.group(2)!.trim();
    switch (key) {
      case 'konu':
        s.topic = val;
      case 'cevap':
        final l = RegExp(r'\b([A-Ea-e])\b').firstMatch(val);
        s.answer = l != null ? l.group(1)!.toUpperCase() : val;
      case 'kural':
        s.rule = val;
      default:
        // "ekran | ses": son " | " ayırır (|AB| gibi mutlak değer çizgileri bölmesin).
        final bar = val.lastIndexOf(' | ');
        if (bar > 0) {
          s.steps.add(SolStep(val.substring(0, bar).trim(), val.substring(bar + 3).trim()));
        } else {
          s.steps.add(SolStep(val, val));
        }
    }
  }
  return s;
}

const _letters = {
  'A': 'a', 'B': 'be', 'C': 'ce', 'Ç': 'çe', 'D': 'de', 'E': 'e', 'F': 'fe', 'G': 'ge', 'Ğ': 'yumuşak ge', 'H': 'he',
  'I': 'ı', 'İ': 'i', 'J': 'je', 'K': 'ke', 'L': 'le', 'M': 'me', 'N': 'ne', 'O': 'o', 'Ö': 'ö', 'P': 'pe', 'R': 're',
  'S': 'se', 'Ş': 'şe', 'T': 'te', 'U': 'u', 'Ü': 'ü', 'V': 've', 'Y': 'ye', 'Z': 'ze', 'X': 'iks', 'W': 've', 'Q': 'kü',
};

const _keepUpper = {'TYT', 'AYT', 'YKS', 'EBOB', 'EKOK', 'DNA', 'RNA', 'ATP', 'PDF', 'MEB', 'ÖSYM', 'LGS', 'TL'};

/// Sesli okunacak metni doğal Türkçeye çevirir: semboller sözle, harf grupları bitişik.
String speakable(String text) {
  var t = text;
  t = t.replaceAllMapped(RegExp(r'\|([A-ZÇĞİÖŞÜ]{1,4})\|'), (m) => m[1]!);
  t = t
      .replaceAll('²', ' kare')
      .replaceAll('³', ' küp')
      .replaceAll(RegExp(r'\^2\b'), ' kare')
      .replaceAll(RegExp(r'\^3\b'), ' küp')
      .replaceAll(RegExp(r'√\s*'), 'karekök ')
      .replaceAll('π', 'pi')
      .replaceAll('°', ' derece')
      .replaceAll('≤', ' küçük eşittir ')
      .replaceAll('≥', ' büyük eşittir ')
      .replaceAll('≠', ' eşit değildir ')
      .replaceAll('⊥', ' diktir ')
      .replaceAll(RegExp(r'\s*=\s*'), ' eşittir ')
      .replaceAll(RegExp(r'\s*\+\s*'), ' artı ')
      .replaceAll(RegExp(r'\s*[·×*]\s*'), ' çarpı ')
      .replaceAllMapped(RegExp(r'(\d)\s*[−-]\s*(\d)'), (m) => '${m[1]} eksi ${m[2]}')
      .replaceAll('−', ' eksi ')
      .replaceAllMapped(RegExp(r'(\d)\s*/\s*(\d)'), (m) => '${m[1]} bölü ${m[2]}')
      .replaceAll(RegExp(r'[<>]'), ' ');
  // Harf grupları: "ABC" → "abece", "BD" → "bede"; tek büyük harf "A noktası" → "a noktası".
  t = t.replaceAllMapped(RegExp(r"(?<![\p{L}\d])([A-ZÇĞİÖŞÜ]{1,4})(?![\p{L}\d])", unicode: true), (m) {
    final w = m[1]!;
    if (_keepUpper.contains(w)) return w;
    return w.split('').map((c) => _letters[c] ?? c).join();
  });
  // Tek küçük değişkenler: x, y, z, a, b → iks, ye, ze
  t = t.replaceAllMapped(RegExp(r'(?<![\p{L}\d])([xyz])(?![\p{L}\d])', unicode: true), (m) => {'x': 'iks', 'y': 'ye', 'z': 'ze'}[m[1]]!);
  return t.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'\s+([,.!?;:])'), r'$1').trim();
}

/// Oynatıcı için sesli metin listesi: giriş, adımlar, cevap, kural.
List<String> narration(Solution s, int number) => [
      '$number. soru. ${s.topic.isEmpty ? '' : '${s.topic.split('•').last.trim()}. '}Önce soruya birlikte bakalım.',
      for (final st in s.steps) speakable(st.say),
      if (s.answer.isNotEmpty) 'Doğru cevap: ${s.answer.length == 1 ? '${_letters[s.answer] ?? s.answer} seçeneği' : s.answer}.',
      if (s.rule.isNotEmpty) 'Aklında kalsın: ${speakable(s.rule)}',
    ];
