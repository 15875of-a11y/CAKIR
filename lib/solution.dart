import 'dart:convert';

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
  return t.replaceAll(RegExp(r'\s+'), ' ').replaceAllMapped(RegExp(r'\s+([,.!?;:])'), (m) => m[1]!).trim();
}

/// Oynatıcı için sesli metin listesi: giriş, adımlar, cevap, kural.
List<String> narration(Solution s, int number) => [
      '$number. soru. ${s.topic.isEmpty ? '' : '${s.topic.split('•').last.trim()}. '}Önce soruya birlikte bakalım.',
      for (final st in s.steps) speakable(st.say),
      if (s.answer.isNotEmpty) 'Doğru cevap: ${s.answer.length == 1 ? '${_letters[s.answer] ?? s.answer} seçeneği' : s.answer}.',
      if (s.rule.isNotEmpty) 'Aklında kalsın: ${speakable(s.rule)}',
    ];

// ---------------------------------------------------------------------------
// Video çözüm: Gemini'den animasyon senaryosu (JSON) → oynatıcıya giden sahne
// ---------------------------------------------------------------------------

/// Gemini'ye giden istem: soruyu çözüp Mert Hoca / 3Blue1Brown tarzı bir video senaryosu yazar.
String videoPrompt({bool forPaste = false}) => '''Ekteki görselde bir YKS sorusu var. Önce soruyu kendin dikkatlice çöz ve cevabı kontrol et.
Sonra çözümü sakin, sabırlı bir öğretmenin anlattığı kısa bir animasyonlu video senaryosu olarak ver.
Tarz: önce merak uyandır, sonra fikri adım adım kur, en sonda cevabı ve akılda kalacak kuralı söyle.
${forPaste ? 'Cevabı yalnızca bir ```json kod bloğu içinde ver.' : 'Yalnızca JSON döndür.'} Biçim:
{
  "konu": "TYT Geometri • Dörtgenler",
  "merak": {"yazi": "ekranda görünecek kısa merak sorusu (en çok 12 kelime)", "ses": "videonun başında söylenecek, merak uyandıran 1-2 kısa cümle"},
  "sekil": null,
  "adimlar": [
    {"ses": "sesli anlatım", "yazi": "ekranda yazacak kısa ifade", "vurgula": [["A","C"]], "noktalar": ["O"], "renk": "kirmizi"}
  ],
  "cevap": {"harf": "B", "deger": "12"},
  "kural": {"yazi": "akılda kalacak tek cümle", "ses": "aynı cümlenin sesli hali"}
}
Geometri sorusunda "sekil" şöyle olsun (değilse null):
{"noktalar": {"A": [0, 0], "B": [6, 0], "C": [6, 4]}, "kenarlar": [["A","B"], ["B","C"]], "uzunluklar": [{"kenar": ["A","B"], "yazi": "6"}], "dik_acilar": [["A","B","C"]], "cemberler": [{"merkez": "O", "yaricap": 3}], "ses": "şekli çizerken söylenecek 1 cümle"}

Kurallar:
- 4 ile 7 adım yaz. Her adımda tek fikir. İlk adımda neyin sorulduğunu söyle, sonra çözüm fikrini, sonra hesabı.
- "ses" alanları konuşur gibi, sakin ve kısa cümleler olsun. Sembol kullanma: |AB| yerine "abe", x² yerine "iks kare", √ yerine "karekök", = yerine "eşittir".
- Harfleri bitişik ve doğal oku: AB → abe, BC → bece, ABC üçgeni → abece üçgeni.
- "yazi" alanları kısa olsun (en çok 40 karakter); ², √, ⊥, ·, π, ° gibi semboller kullanabilirsin.
- Şekil koordinatlarını sorudaki şekle benzeyecek ve verilen ölçülere yakın olacak biçimde uydur (y ekseni yukarı doğru). Şekildeki her noktayı "noktalar"a ekle.
- "vurgula": o adımda parlatılacak kenarlar; "renk": "kirmizi" ya da "mavi". Şekil yoksa boş liste ver.
- Cevap şıklardan biri olmalı; "harf" şıkkın harfi, "deger" o şıkkın değeri.''';

class VideoStep {
  VideoStep({required this.say, required this.write, this.hl = const [], this.pts = const [], this.color = 'red'});
  final String say, write, color;
  final List<List<String>> hl;
  final List<String> pts;
}

class VideoScript {
  VideoScript({
    required this.topic,
    required this.hookShow,
    required this.hookSay,
    required this.steps,
    this.figure,
    this.figureSay = '',
    this.letter = '',
    this.value = '',
    this.ruleText = '',
    this.ruleSay = '',
  });
  final String topic, hookShow, hookSay, figureSay, letter, value, ruleText, ruleSay;
  final Map<String, dynamic>? figure; // oynatıcının beklediği biçimde
  final List<VideoStep> steps;

  /// Oynatıcıya (web/soru/video.js) giden sahne. Sesli metinler doğal Türkçeye çevrilir.
  Map<String, dynamic> toScene(int number) => {
        'title': topic,
        'hook': {'show': hookShow, 'say': speakable(hookSay)},
        'question': {'say': '$number. soru. Önce soruya birlikte bakalım. Biraz düşün.'},
        'figure': figure == null ? null : {...figure!, 'say': speakable(figureSay.isEmpty ? 'Şekli çizelim.' : figureSay)},
        'steps': [
          for (final s in steps)
            {'say': speakable(s.say), 'write': s.write, 'hl': s.hl, 'pts': s.pts, 'color': s.color},
        ],
        'answer': {
          'letter': letter,
          'value': value,
          'say': letter.isNotEmpty
              ? 'Doğru cevap: ${_letters[letter] ?? letter} seçeneği${value.isEmpty ? '' : ', ${speakable(value)}'}.'
              : 'Cevap: ${speakable(value)}.',
        },
        'rule': ruleText.isEmpty ? null : {'text': ruleText, 'say': 'Aklında kalsın: ${speakable(ruleSay.isEmpty ? ruleText : ruleSay)}'},
      };
}

String _str(Object? v) => v == null ? '' : '$v'.trim();

List<String> _names(Object? v) => v is List ? [for (final x in v) _str(x)].where((x) => x.isNotEmpty).toList() : const [];

List<List<String>> _pairs(Object? v) {
  if (v is! List) return const [];
  final out = <List<String>>[];
  for (final x in v) {
    if (x is List && x.length >= 2) {
      out.add([_str(x[0]), _str(x[1])]);
    } else if (x is String && RegExp(r'^[A-ZÇĞİÖŞÜ][A-ZÇĞİÖŞÜ]$').hasMatch(x.replaceAll(RegExp(r'[\[\]|]'), ''))) {
      final y = x.replaceAll(RegExp(r'[\[\]|]'), '');
      out.add([y[0], y[1]]);
    }
  }
  return out;
}

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse(_str(v).replaceAll(',', '.'));

Map<String, dynamic>? _figure(Object? f) {
  if (f is! Map) return null;
  final pts = <String, List<double>>{};
  final raw = f['noktalar'] ?? f['points'];
  if (raw is Map) {
    for (final e in raw.entries) {
      final v = e.value;
      if (v is List && v.length >= 2) {
        final x = _num(v[0]), y = _num(v[1]);
        if (x != null && y != null) pts[_str(e.key)] = [x, y];
      }
    }
  }
  if (pts.length < 2) return null;
  final segs = _pairs(f['kenarlar'] ?? f['segments']).where((p) => pts.containsKey(p[0]) && pts.containsKey(p[1])).toList();
  final labels = <Map<String, String>>[];
  for (final l in (f['uzunluklar'] ?? f['labels'] ?? const []) as List) {
    if (l is! Map) continue;
    final k = _pairs([l['kenar'] ?? l['edge']]);
    if (k.isEmpty || _str(l['yazi']).isEmpty) continue;
    labels.add({'a': k[0][0], 'b': k[0][1], 'text': _str(l['yazi'])});
  }
  final right = [
    for (final r in (f['dik_acilar'] ?? const []) as List)
      if (r is List && r.length == 3) [for (final x in r) _str(x)],
  ];
  final circles = [
    for (final c in (f['cemberler'] ?? const []) as List)
      if (c is Map && pts.containsKey(_str(c['merkez'])) && _num(c['yaricap']) != null) {'c': _str(c['merkez']), 'r': _num(c['yaricap'])},
  ];
  return {'points': pts, 'segments': segs, 'labels': labels, 'right': right, 'circles': circles};
}

/// Gemini cevabını (düz JSON ya da ```json bloğu) senaryoya çevirir; olmazsa null.
VideoScript? parseVideoScript(String text) {
  var t = text.trim();
  final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(t);
  if (fence != null) t = fence.group(1)!.trim();
  final a = t.indexOf('{'), b = t.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  t = t.substring(a, b + 1);
  Object? j;
  try {
    j = jsonDecode(t);
  } catch (_) {
    try {
      j = jsonDecode(t.replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!));
    } catch (_) {
      return null;
    }
  }
  if (j is! Map) return null;
  final steps = <VideoStep>[];
  for (final s in (j['adimlar'] ?? j['steps'] ?? const []) as List) {
    if (s is! Map) continue;
    final say = _str(s['ses']), write = _str(s['yazi']);
    if (say.isEmpty && write.isEmpty) continue;
    final renk = _str(s['renk']).toLowerCase();
    steps.add(VideoStep(
      say: say.isEmpty ? write : say,
      write: write.length > 60 ? '${write.substring(0, 58)}…' : write,
      hl: _pairs(s['vurgula']),
      pts: _names(s['noktalar']),
      color: renk.startsWith('mav') || renk == 'blue' ? 'blue' : 'red',
    ));
  }
  if (steps.isEmpty) return null;
  final merak = j['merak'];
  final cevap = j['cevap'];
  final kural = j['kural'];
  final fig = _figure(j['sekil']);
  var letter = cevap is Map ? _str(cevap['harf']).toUpperCase() : _str(cevap).toUpperCase();
  final lm = RegExp(r'\b([A-E])\b').firstMatch(letter);
  letter = lm?.group(1) ?? (letter.length == 1 ? letter : '');
  final hookSay = merak is Map ? _str(merak['ses']) : _str(merak);
  return VideoScript(
    topic: _str(j['konu']),
    hookShow: merak is Map && _str(merak['yazi']).isNotEmpty ? _str(merak['yazi']) : (hookSay.isEmpty ? 'Bu soruyu birlikte çözelim.' : hookSay),
    hookSay: hookSay.isEmpty ? 'Bu soruyu birlikte, adım adım çözelim.' : hookSay,
    steps: steps,
    figure: fig,
    figureSay: j['sekil'] is Map ? _str((j['sekil'] as Map)['ses']) : '',
    letter: letter,
    value: cevap is Map ? _str(cevap['deger']) : '',
    ruleText: kural is Map ? _str(kural['yazi']) : _str(kural),
    ruleSay: kural is Map ? _str(kural['ses']) : '',
  );
}
