import 'models.dart';
import 'place.dart';
import 'state.dart';
import 'util.dart';

/// Sesle/yazıyla anlatılan günü çalışma kayıtlarına çevirir.
/// Örn: "trigonometriden 30 soru çözdüm 18 doğru 12 yanlış, 65 dakika sürdü.
///       ondan sonra limit hızı bitirdim. saat 3'te oturdum 5'te kalktım"
class DictEntry {
  DictEntry({this.topicId, this.subjectId, this.plan = false, this.day});
  String? topicId;
  String? subjectId;
  int questions = 0, correct = 0, wrong = 0, minutes = 0;
  bool finished = false;
  bool studying = false;

  /// Plan mı ("yarın 2 saat kimya çalışacağım") yoksa yapılmış çalışma mı.
  bool plan;

  /// Planın / kaydın günü (null: bugün).
  DateTime? day;

  /// Planda süre söylendi mi (söylenmediyse boş saate göre dağıtılır).
  bool minutesGiven = false;

  /// Listede olmayan başlık ("Türev").
  String note = '';

  /// Söylenenin derli toplu hâli: "Üçgenler konusunda hocanın videosunu izle".
  String detail = '';

  /// "Yaptım" denen çalışmanın düştüğü seçim (tik atılır).
  String? pickId;

  /// "yapamadım", "çalışmadım": kayıt değil.
  bool notDone = false;

  /// Nerede: 'okul', 'ev', 'dershane', 'kurs', 'kutuphane' ya da ''.
  String place = '';

  /// "2 ders geometri": okul dersi sayısı; "3 test": test sayısı.
  int lessons = 0, tests = 0;

  /// Süre ya da soru sayısı ders/test sayısından tahmin edildi.
  bool minutesEstimated = false, questionsEstimated = false;

  void addDetail(String d) {
    if (d.isEmpty) return;
    if (detail.isEmpty) {
      detail = _cap(d);
    } else if (!fold(detail).contains(fold(d))) {
      detail = '$detail, $d';
    }
  }

  bool get hasNumbers => questions > 0 || correct > 0 || wrong > 0 || minutes > 0;
  bool get hasTarget => topicId != null || subjectId != null;
  bool get useful => plan
      ? (hasTarget || minutes > 0)
      : !notDone && (hasNumbers || (topicId != null && (finished || studying)) || (pickId != null && (finished || studying)));
}

class DictResult {
  DictResult(this.entries, {this.sessionMinutes});
  final List<DictEntry> entries;

  /// "3'te oturdum 5'te kalktım" gibi oturma-kalkma saatlerinden çıkan süre.
  final int? sessionMinutes;

  List<DictEntry> get plans => [for (final e in entries) if (e.plan) e];
  List<DictEntry> get done => [for (final e in entries) if (!e.plan) e];

  int get questions => done.fold(0, (a, e) => a + e.questions);
  int get minutes => done.fold(0, (a, e) => a + e.minutes);
  int get plannedMinutes => plans.fold(0, (a, e) => a + e.minutes);
}

// ---------------------------------------------------------------------------
// Sayı kelimeleri → rakam
// ---------------------------------------------------------------------------

const _units = {
  'bir': 1,
  'iki': 2,
  'uc': 3,
  'dort': 4,
  'bes': 5,
  'alti': 6,
  'yedi': 7,
  'sekiz': 8,
  'dokuz': 9,
  'on': 10,
  'yirmi': 20,
  'otuz': 30,
  'kirk': 40,
  'elli': 50,
  'altmis': 60,
  'yetmis': 70,
  'seksen': 80,
  'doksan': 90,
};
const _suffixes = ['', 'te', 'ta', 'de', 'da', 'ten', 'tan', 'den', 'dan', 'e', 'a', 'ye', 'ya'];

/// "on" aynı zamanda "o" zamirinin ekli hâli olabilir (ondan, ona…): sadece saat ekleriyle say.
const _onSuffixes = ['', 'te', 'ta', 'da', 'de'];

/// "beşte" → (5, "te"); sayı kelimesi değilse null.
(int, String)? _numWord(String w) {
  for (final e in _units.entries) {
    if (!w.startsWith(e.key)) continue;
    final rest = w.substring(e.key.length);
    if ((e.key == 'on' ? _onSuffixes : _suffixes).contains(rest)) return (e.value, rest);
  }
  if (w == 'yuz' || w == 'yuzde') return (100, '');
  if (w == 'bin') return (1000, '');
  return null;
}

/// Katlanmış metindeki sayı kelimelerini rakama çevirir ("kırk beş" → "45", "beşte" → "5te").
String digitize(String folded) {
  final words = folded.split(RegExp(r'\s+'));
  final out = <String>[];
  var cur = 0, total = 0;
  var inNum = false;
  String pendingSuffix = '';
  void flush() {
    if (inNum) out.add('${total + cur}$pendingSuffix');
    inNum = false;
    cur = total = 0;
    pendingSuffix = '';
  }

  for (final raw in words) {
    final m = RegExp(r'^([a-z]+)([^a-z]*)$').firstMatch(raw);
    final w = m?.group(1) ?? '';
    final punct = m?.group(2) ?? '';
    final n = m == null ? null : _numWord(w);
    // "bir" tek başına çoğu zaman "bir şey" demek; sadece başka sayı/birimle anlamlı, yine de 1 say.
    if (n != null) {
      final (v, suf) = n;
      if (v == 100) {
        cur = (cur == 0 ? 1 : cur) * 100;
      } else if (v == 1000) {
        total += (cur == 0 ? 1 : cur) * 1000;
        cur = 0;
      } else if (inNum && v < 10 && cur % 10 == 0 && cur > 0) {
        cur += v;
      } else if (inNum && v >= 10 && cur % 100 == 0 && cur > 0) {
        cur += v;
      } else {
        flush();
        cur = v;
      }
      inNum = true;
      pendingSuffix = suf;
      if (suf.isNotEmpty || punct.isNotEmpty) {
        pendingSuffix = suf + punct;
        flush();
      }
      continue;
    }
    flush();
    out.add(raw);
  }
  flush();
  return out.join(' ');
}

// ---------------------------------------------------------------------------
// Konu eşleştirme
// ---------------------------------------------------------------------------

const _stop = {
  've',
  'ile',
  'veya',
  'icin',
  'konu',
  'konusu',
  'konusunu',
  'konusundan',
  'konusunda',
  'temel',
  'giris',
  'kavramlar',
  'kavramlari',
  'ozellikleri',
  'bir',
  'olarak',
  'cesitleri',
  'uygulamalari',
};

const _subjectWords = {
  'turkce': 'tur',
  'paragraf': 'tur',
  'matematik': 'mat',
  'matemati': 'mat', // matematiğe
  'mat': 'mat',
  'geometri': 'mat',
  'geo': 'mat',
  'fizik': 'fiz',
  'fizig': 'fiz', // fiziğe
  'kimya': 'kim',
  'biyoloji': 'biy',
  'tarih': 'tar',
  'cografya': 'cog',
  'felsefe': 'fel',
  'din': 'din',
  'edebiyat': 'edb',
  'literatur': 'edb',
};

/// Konu listesinde (henüz) olmayan ama sık söylenen başlıklar → ders + etiket.
/// "Türev 1 saat" → AYT Matematik • Türev.
const _hints = <String, (String, String)>{
  'turev': ('ayt-mat', 'Türev'),
  'limit': ('ayt-mat', 'Limit'),
  'integral': ('ayt-mat', 'İntegral'),
  'logaritma': ('ayt-mat', 'Logaritma'),
  'trigonometri': ('ayt-mat', 'Trigonometri'),
  'polinom': ('ayt-mat', 'Polinomlar'),
  'karmasik': ('ayt-mat', 'Karmaşık Sayılar'),
  'dizi': ('ayt-mat', 'Diziler'),
  'olasilik': ('tyt-mat', 'Olasılık'),
  'permutasyon': ('tyt-mat', 'Permütasyon'),
  'kombinasyon': ('tyt-mat', 'Kombinasyon'),
  'problem': ('tyt-mat', 'Problemler'),
  'uslu': ('tyt-mat', 'Üslü Sayılar'),
  'koklu': ('tyt-mat', 'Köklü Sayılar'),
  'mutlak': ('tyt-mat', 'Mutlak Değer'),
  'fonksiyon': ('ayt-mat', 'Fonksiyonlar'),
  'ucgen': ('tyt-mat', 'Üçgenler'),
  'dilbilgisi': ('tyt-tur', 'Dil Bilgisi'),
  'sozcuk': ('tyt-tur', 'Sözcükte Anlam'),
  'cumlede': ('tyt-tur', 'Cümlede Anlam'),
  'organik': ('ayt-kim', 'Organik Kimya'),
  'asit': ('ayt-kim', 'Asitler ve Bazlar'),
  'cozelti': ('ayt-kim', 'Çözeltiler'),
  'elektrokimya': ('ayt-kim', 'Elektrokimya'),
  'gazlar': ('ayt-kim', 'Gazlar'),
  'mol': ('tyt-kim', 'Mol'),
  'vektor': ('ayt-fiz', 'Vektörler'),
  'elektrik': ('ayt-fiz', 'Elektrik'),
  'manyetizma': ('ayt-fiz', 'Manyetizma'),
  'optik': ('tyt-fiz', 'Optik'),
  'dalga': ('tyt-fiz', 'Dalgalar'),
  'momentum': ('ayt-fiz', 'Momentum'),
  'tork': ('ayt-fiz', 'Tork'),
  'salinim': ('ayt-fiz', 'Basit Harmonik Hareket'),
  'atis': ('ayt-fiz', 'Atışlar'),
  'hucre': ('tyt-biy', 'Hücre'),
  'genetik': ('ayt-biy', 'Genetik'),
  'ekoloji': ('tyt-biy', 'Ekoloji'),
  'sinir': ('ayt-biy', 'Sinir Sistemi'),
  // Geometri (söylenen adlar müfredattaki uzun adlardan farklı)
  'geometri': ('tyt-mat', 'Geometri'),
  'paragraf': ('tyt-tur', 'Paragraf'),
  'aci': ('tyt-mat', 'Açılar'),
  'dortgen': ('ayt-mat', 'Dörtgenler'),
  'yamuk': ('ayt-mat', 'Dörtgenler'),
  'paralelkenar': ('ayt-mat', 'Dörtgenler'),
  'eskenar': ('tyt-mat', 'Üçgenler'),
  'ikizkenar': ('tyt-mat', 'Üçgenler'),
  'pisagor': ('tyt-mat', 'Pisagor'),
  'benzerlik': ('tyt-mat', 'Benzerlik'),
  'cokgen': ('ayt-mat', 'Çokgenler'),
  'cember': ('ayt-mat', 'Çember ve Daire'),
  'daire': ('ayt-mat', 'Çember ve Daire'),
  'kati': ('ayt-mat', 'Katı Cisimler'),
  'prizma': ('ayt-mat', 'Katı Cisimler'),
  'analitik': ('tyt-mat', 'Analitik Geometri'),
  // Matematik
  'basamak': ('tyt-mat', 'Sayı Basamakları'),
  'bolunebilme': ('tyt-mat', 'Bölünebilme'),
  'ebob': ('tyt-mat', 'EBOB – EKOK'),
  'ekok': ('tyt-mat', 'EBOB – EKOK'),
  'rasyonel': ('tyt-mat', 'Rasyonel Sayılar'),
  'ondalik': ('tyt-mat', 'Ondalık Sayılar'),
  'oran': ('tyt-mat', 'Oran – Orantı'),
  'denklem': ('tyt-mat', 'Denklemler'),
  'esitsizlik': ('tyt-mat', 'Eşitsizlikler'),
  'yuzde': ('tyt-mat', 'Yüzde Problemleri'),
  'kar zarar': ('tyt-mat', 'Kâr – Zarar'),
  'faiz': ('tyt-mat', 'Kâr – Zarar'),
  'kume': ('tyt-mat', 'Kümeler'),
  'istatistik': ('tyt-mat', 'Veri ve İstatistik'),
  'grafik': ('tyt-mat', 'Veri ve İstatistik'),
  'parabol': ('ayt-mat', 'Parabol'),
  'ikinci derece': ('ayt-mat', 'İkinci Dereceden Denklemler'),
  'binom': ('ayt-mat', 'Binom'),
  'seri': ('ayt-mat', 'Diziler'),
  'ustel': ('ayt-mat', 'Üstel Fonksiyonlar'),
  // Fizik
  'kuvvet': ('tyt-fiz', 'Kuvvet ve Hareket'),
  'newton': ('tyt-fiz', 'Kuvvet ve Hareket'),
  'enerji': ('tyt-fiz', 'İş, Güç ve Enerji'),
  'sicaklik': ('tyt-fiz', 'Isı ve Sıcaklık'),
  'basinc': ('tyt-fiz', 'Basınç'),
  'kaldirma': ('tyt-fiz', 'Kaldırma Kuvveti'),
  'elektrostatik': ('tyt-fiz', 'Elektrostatik'),
  'akim': ('tyt-fiz', 'Elektrik Akımı'),
  'mercek': ('tyt-fiz', 'Optik'),
  'ayna': ('tyt-fiz', 'Optik'),
  'kirilma': ('tyt-fiz', 'Optik'),
  'cembersel': ('ayt-fiz', 'Çembersel Hareket'),
  'induksiyon': ('ayt-fiz', 'İndüksiyon'),
  'modern fizik': ('ayt-fiz', 'Modern Fizik'),
  'atom fizigi': ('ayt-fiz', 'Atom Fiziği'),
  // Kimya
  'atom': ('tyt-kim', 'Atom ve Periyodik Sistem'),
  'periyodik': ('tyt-kim', 'Atom ve Periyodik Sistem'),
  'bag': ('tyt-kim', 'Kimyasal Türler Arası Etkileşimler'),
  'etkilesim': ('tyt-kim', 'Kimyasal Türler Arası Etkileşimler'),
  'tepkime': ('tyt-kim', 'Kimyasal Tepkimeler'),
  'karisim': ('tyt-kim', 'Karışımlar'),
  'denge': ('ayt-kim', 'Kimyasal Denge'),
  'pil': ('ayt-kim', 'Elektrokimya'),
  'hidrokarbon': ('ayt-kim', 'Organik Kimya'),
  // Biyoloji
  'sindirim': ('ayt-biy', 'Sindirim Sistemi'),
  'dolasim': ('ayt-biy', 'Dolaşım Sistemi'),
  'solunum': ('ayt-biy', 'Solunum'),
  'bosaltim': ('ayt-biy', 'Boşaltım Sistemi'),
  'hormon': ('ayt-biy', 'Endokrin Sistem'),
  'endokrin': ('ayt-biy', 'Endokrin Sistem'),
  'duyu': ('ayt-biy', 'Duyu Organları'),
  'ureme': ('ayt-biy', 'Üreme'),
  'mitoz': ('tyt-biy', 'Hücre Bölünmeleri'),
  'mayoz': ('tyt-biy', 'Hücre Bölünmeleri'),
  'kalitim': ('tyt-biy', 'Kalıtım'),
  'fotosentez': ('ayt-biy', 'Fotosentez'),
  'protein': ('ayt-biy', 'Protein Sentezi'),
  'dna': ('ayt-biy', 'Nükleik Asitler'),
  'evrim': ('ayt-biy', 'Evrim'),
  'bitki': ('ayt-biy', 'Bitki Biyolojisi'),
  'canlilarin': ('tyt-biy', 'Canlıların Ortak Özellikleri'),
  // Türkçe
  'yazim': ('tyt-tur', 'Yazım Kuralları'),
  'imla': ('tyt-tur', 'Yazım Kuralları'),
  'noktalama': ('tyt-tur', 'Noktalama İşaretleri'),
  'ses bilgisi': ('tyt-tur', 'Ses Bilgisi'),
  'ses olay': ('tyt-tur', 'Ses Bilgisi'),
  'fiilimsi': ('tyt-tur', 'Fiilimsiler'),
  'ogeler': ('tyt-tur', 'Cümlenin Ögeleri'),
  'anlatim bozuk': ('tyt-tur', 'Anlatım Bozuklukları'),
  'sozcuk tur': ('tyt-tur', 'Sözcük Türleri'),
  'zamir': ('tyt-tur', 'Zamirler'),
  'sifat': ('tyt-tur', 'Sıfatlar'),
  'zarf': ('tyt-tur', 'Zarflar'),
  'edat': ('tyt-tur', 'Edat, Bağlaç, Ünlem'),
  'baglac': ('tyt-tur', 'Edat, Bağlaç, Ünlem'),
  // Edebiyat
  'divan': ('ayt-edb', 'Divan Edebiyatı'),
  'halk edebiyat': ('ayt-edb', 'Halk Edebiyatı'),
  'tanzimat': ('ayt-edb', 'Tanzimat Edebiyatı'),
  'servet': ('ayt-edb', 'Servet-i Fünun'),
  'milli edebiyat': ('ayt-edb', 'Milli Edebiyat'),
  'cumhuriyet donemi': ('ayt-edb', 'Cumhuriyet Dönemi'),
  'siir': ('ayt-edb', 'Şiir Bilgisi'),
  'roman': ('ayt-edb', 'Roman'),
  'tiyatro': ('ayt-edb', 'Tiyatro'),
  // Tarih / Coğrafya
  'osmanli': ('tyt-tar', 'Osmanlı Tarihi'),
  'selcuklu': ('tyt-tar', 'Türk-İslam Devletleri'),
  'kurtulus': ('tyt-tar', 'Kurtuluş Savaşı'),
  'ataturk': ('tyt-tar', 'Atatürk İlke ve İnkılapları'),
  'iklim': ('tyt-cog', 'İklim'),
  'harita': ('tyt-cog', 'Harita Bilgisi'),
  'nufus': ('tyt-cog', 'Nüfus'),
  'goc': ('tyt-cog', 'Göç'),
  'yerlesme': ('tyt-cog', 'Yerleşme'),
  'afet': ('tyt-cog', 'Doğal Afetler'),
};

/// Yalnız etiket olarak tutulan genel başlıklar: dar bir konuya bağlanmaz ("geometri" ≠ "Geometrik Dönüşümler").
const _labelOnly = {'geometri', 'paragraf', 'problem'};

/// Konu eşleşmesinde sayılmayan sözcükler (soru, süre, fiiller, günler).
final _noiseRe = RegExp(
  r'^(?:soru|dogru|yanlis|dakika|saat|bucuk|yarim|calis|cozd|cozec|cozuc|cozme|yapac|yapt|yapca|bitir|bitti|bugun|yarin|sonra|tane|test|gun|hafta|aksam|sabah|ayir|olsun|istiyorum|plan'
  r'|surd|surec|cikt|gect|aldi|oldu|tuttu|otur|kalk|basla|yaklasik|toplam|serbest|karisik|genel)',
);

List<String> _tokens(String folded) => [
  for (final w in folded.split(RegExp(r"[^a-z0-9]+")))
    if (w.length >= 3) w,
];

bool _stemMatch(String a, String b) {
  final s = a.length <= b.length ? a : b;
  final l = identical(s, a) ? b : a;
  if (s.length < 4) return s == l;
  final k = s.length >= 6 ? s.length - 1 : s.length; // "trigonometrik" ~ "trigonometriden"
  return l.startsWith(s.substring(0, k < 5 ? s.length : k));
}

class _TopicIndex {
  _TopicIndex(AppState s) {
    for (final e in s.curriculum.exams) {
      for (final sub in s.visibleSubjects(e)) {
        for (final t in sub.topics) {
          final toks = {
            for (final w in _tokens(fold(t.name)))
              if (!_stop.contains(w)) w,
          }.toList();
          if (toks.isNotEmpty) items.add((t, toks));
        }
      }
    }
  }
  final items = <(Topic, List<String>)>[];

  Topic? find(List<String> words, {String? subjectKey, String? exam}) => findScored(words, subjectKey: subjectKey, exam: exam)?.topic;

  ({Topic topic, int hit, double ratio})? findScored(List<String> words0, {String? subjectKey, String? exam}) {
    final words = [for (final w in words0) if (!_noiseRe.hasMatch(w)) w];
    Topic? best;
    var bestHit = 0;
    var bestScore = 0.0;
    var bestRatio = 0.0;
    for (final (t, toks) in items) {
      final sid = t.unit.subject.id;
      if (subjectKey != null && !sid.endsWith('-$subjectKey')) continue;
      if (exam != null && !sid.startsWith(exam)) continue;
      var hit = 0;
      for (final k in toks) {
        if (_subjectWords.keys.any((sw) => sw.length >= 4 && _stemMatch(sw, k))) continue; // "fizik" tek başına konu değil
        if (words.any((w) => _stemMatch(w, k))) hit++;
      }
      if (hit == 0) continue;
      final ratio = hit / toks.length;
      if (hit < 2 && ratio < 0.5 && !(toks.length <= 3 && toks.any((k) => k.length >= 7) && hit >= 1)) continue;
      final score = hit + ratio;
      if (score > bestScore) {
        bestScore = score;
        bestHit = hit;
        bestRatio = ratio;
        best = t;
      }
    }
    return best == null ? null : (topic: best, hit: bestHit, ratio: bestRatio);
  }
}

// ---------------------------------------------------------------------------
// Ayrıştırma
// ---------------------------------------------------------------------------

/// Gelecek / niyet: "çalışacağım", "yapcam", "çözeceğim", "istiyorum", "olsun".
final _futureRe = RegExp(
  r'(?:acak|ecek|acag|eceg)|\b\w+[bcdfghjklmnprstvyz](?:cam|cem)\b|\b\w+(?:icam|icem|ucam|ucem)\b'
  r'|\b(?:istiyorum|isterim|planliyorum|planlad\w*|planla|olsun|hedefim|hedefliyorum|niyetim)\b',
);

/// Geçmiş: "çözdüm", "çalıştım", "bitirdik", "sürdü".
final _pastRe = RegExp(r'\b\w{2,}(?:dim|dum|tim|tum|dik|duk|tik|tuk)\b|\b\w{3,}(?:di|du|ti|tu)\b');

const _weekdayWords = ['pazartesi', 'sali', 'carsamba', 'persembe', 'cuma', 'cumartesi', 'pazar'];

/// Cümlede geçen gün: bugün, yarın, öbür gün, dün, hafta günleri, "3 gün sonra", "haftaya".
DateTime? dayIn(String c, DateTime t0) {
  if (RegExp(r'\b(?:obur\s*gun|ertesi\s*gun|yarindan\s*sonra)').hasMatch(c)) return addDays(t0, 2);
  if (RegExp(r'\byarin').hasMatch(c)) return addDays(t0, 1);
  if (RegExp(r'\b(?:evvelsi\s*gun|dunden\s*once)').hasMatch(c)) return addDays(t0, -2);
  if (RegExp(r'\bdun(?:ku|de)?\b').hasMatch(c)) return addDays(t0, -1);
  final later = RegExp(r'(\d+)\s*gun\s*sonra').firstMatch(c);
  if (later != null) return addDays(t0, int.parse(later.group(1)!));
  final next = RegExp(r'\bhaftaya\b|\bgelecek\s*hafta').hasMatch(c);
  final wd = RegExp(r'\b(pazartesi|sali|carsamba|persembe|cumartesi|cuma|pazar)(?:ya|ye|a|e|da|de|ki|leri)?\b').firstMatch(c);
  if (wd != null) {
    final w = _weekdayWords.indexOf(wd.group(1)!) + 1;
    // "Haftaya cuma": gelecek haftanın cuması. Yalnız "cuma": bu haftanın (geçtiyse gelecek) cuması.
    if (next) return addDays(t0, 7 - (t0.weekday - 1) + (w - 1));
    return addDays(t0, (w - t0.weekday) % 7);
  }
  if (next) return addDays(t0, 7);
  if (RegExp(r'\bbugun').hasMatch(c)) return t0;
  return null;
}

/// Cümledeki süre (dakika): "1 saat", "bir buçuk saat", "yarım saat", "45 dakika".
int _minutesIn(String c) {
  var mins = 0;
  final hm = RegExp(r"(\d+)\s*(bucuk\s*)?saat(?!\s*\d+\s*(?:'|te\b|ta\b|de\b|da\b|[:.]\d))(\s*bucuk)?").firstMatch(c);
  if (hm != null) {
    mins += int.parse(hm.group(1)!) * 60;
    if (hm.group(2) != null || hm.group(3) != null) mins += 30;
  } else if (RegExp(r'yarim\s*saat').hasMatch(c)) {
    mins += 30;
  }
  mins += _first(RegExp(r'(\d+)\s*(?:dakika|dk)'), c) ?? 0;
  return mins;
}

/// Cümledeki ders/konu.
({Topic? topic, String? subjectId, String? note}) _targetIn(String c, _TopicIndex idx, AppState s) {
  final words = _tokens(c);
  String? subjectKey;
  for (final w in words) {
    for (final e in _subjectWords.entries) {
      if (w.startsWith(e.key) && (e.key.length >= 4 || w == e.key)) subjectKey ??= e.value;
    }
  }
  final exam = RegExp(r'\btyt\b').hasMatch(c)
      ? 'tyt'
      : RegExp(r'\bayt\b').hasMatch(c)
      ? 'ayt'
      : null;
  final refersPrev = RegExp(r'\b(bu|o|ayni)\s+konu').hasMatch(c);
  if (refersPrev) return (topic: null, subjectId: null, note: null);
  // Listede olmayan sık başlıklar (türev, limit…): önce o dersin konularında ara.
  (String, String)? hint;
  String? hintKey;
  for (final e in _hints.entries) {
    if (!e.key.contains(' ')) continue;
    if (RegExp('\\b${e.key}').hasMatch(c)) {
      hint ??= e.value;
      hintKey ??= e.key;
    }
  }
  for (final w in words) {
    for (final e in _hints.entries) {
      if (e.key.contains(' ')) continue;
      // kısa anahtarlar ("bag", "aci", "pil", "goc", "dna") tam kelime ya da ekli hâli olmalı
      final ok = e.key.length <= 4 ? RegExp('^${e.key}(?:lar|ler|i|in|a|e|da|de|dan|den|lari|leri|larin|lerin|lari)?\$').hasMatch(w) : w.startsWith(e.key);
      if (ok && hint == null) {
        hint = e.value;
        hintKey = e.key;
      }
    }
  }
  if (hint != null && (subjectKey == null || subjectKey == hint.$1.split('-').last)) {
    final (hsid, label) = hint;
    final key = hintKey!;
    // Yalnız genel başlık söylendiyse ("üçgenler") dar bir konuya ("Benzer Üçgenler Oluşturma") bağlama.
    final hm = _labelOnly.contains(key)
        ? null
        : idx.findScored([for (final w in words) if (w.startsWith(key.split(' ').first)) w], subjectKey: hsid.split('-').last, exam: exam);
    var topic = hm != null && hm.ratio >= 0.5 ? hm.topic : null;
    if (topic == null) {
      final any = idx.findScored(words, exam: exam);
      if (any != null && any.hit >= 2) topic = any.topic;
    }
    if (topic != null) return (topic: topic, subjectId: topic.unit.subject.id, note: null);
    var sid = hsid;
    if (exam != null && s.curriculum.subjectById.containsKey('$exam-${hsid.split('-').last}')) sid = '$exam-${hsid.split('-').last}';
    if (s.curriculum.subjectById.containsKey(sid)) return (topic: null, subjectId: sid, note: label);
  }
  final topic = idx.find(words, subjectKey: subjectKey, exam: exam);
  if (topic != null) return (topic: topic, subjectId: topic.unit.subject.id, note: null);
  if (subjectKey == null) return (topic: null, subjectId: null, note: null);
  final sid = '${exam ?? 'tyt'}-$subjectKey';
  if (s.curriculum.subjectById.containsKey(sid)) return (topic: null, subjectId: sid, note: null);
  if (s.curriculum.subjectById.containsKey('ayt-$subjectKey')) return (topic: null, subjectId: 'ayt-$subjectKey', note: null);
  return (topic: null, subjectId: null, note: null);
}

/// Bir yaprak test kaç soru sayılsın (soru sayısı söylenmediyse).
const questionsPerTest = 12;

/// "din dersinde", "beden dersi boyunca", "boş derste": okuldaki dersin adı.
final _schoolLessonRe = RegExp(r'\b[a-z]+\s+ders(?!h?ane)(?:in|im|imiz)?(?:de|te|inde|imde|imizde|lerinde|lerde|leri|i)?(?:\s+boyunca)?\b');

/// Ders sayısı: "2 ders", "iki derste", "3 ders saati", "1 din dersinde"; sayısız "dersinde/derste" → 1.
int _lessonsIn(String c) {
  for (final m in RegExp(r'(\d+)\s*(?:tane\s*)?(?:([a-z]+)\s+)?ders(?!h?ane)\w*').allMatches(c)) {
    final w = m.group(2);
    if (w != null && RegExp(r'^(?:soru|dakika|dk|saat|test|sayfa|gun)').hasMatch(w)) continue;
    final n = int.parse(m.group(1)!);
    if (n >= 1 && n <= 8) return n;
  }
  if (RegExp(r'\bders(?!h?ane)(?:in|im|imiz)?(?:de|te|inde|imde|imizde|lerinde|lerde)\b|\bders\w*\s+boyunca').hasMatch(c)) return 1;
  return 0;
}

int? _first(RegExp r, String s, [int g = 1]) {
  final m = r.firstMatch(s);
  return m == null ? null : int.tryParse(m.group(g)!);
}

/// [planDefault]: fiil yoksa cümle plan sayılsın mı ("Sesle planla" ekranı).
/// [day]: gün söylenmeyen planlar bu güne yazılır (Ajanda'da seçili gün).
/// [place]: yer söylenmezse kullanılacak yer ("Okulda ne yaptın?" ekranı → 'okul').
DictResult parseDictation(String text, AppState s, {bool planDefault = false, DateTime? day, DateTime? now, String? place}) {
  final idx = _TopicIndex(s);
  final t0 = dayOf(now ?? DateTime.now());
  final plans = <DictEntry>[];
  var mode = planDefault;
  DateTime? planDay = day == null ? null : dayOf(day);
  // "1,5 saat" / "2.5 saat" → dakika (virgül ve nokta cümleyi bölmesin).
  final o0 = text.replaceAll('’', "'").replaceAllMapped(
    RegExp(r'(\d+)[,.](\d+)\s*saat', caseSensitive: false),
    (m) => '${(double.parse('${m[1]}.${m[2]}') * 60).round()} dakika',
  );
  final f0 = fold(o0);
  // Katlama harf harf olduğu için konumlar aynı: ayrıntı, söylenen asıl metinden (Türkçe harfleriyle) alınır.
  final aligned = f0.length == o0.length;
  String origOf(int a, int b) => (aligned ? o0 : f0).substring(a, b).trim();
  final f = digitize(f0);

  // Oturma / kalkma saatleri (tüm metin)
  int? sitAt, upAt;
  final timeRe = RegExp(r"(?:saat\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*'?(?:te|ta|de|da|gibi)?\s+(\w+)");
  for (final m in timeRe.allMatches(f)) {
    final verb = m.group(3)!;
    final h = int.parse(m.group(1)!);
    final mi = int.tryParse(m.group(2) ?? '') ?? 0;
    if (h > 23 || mi > 59) continue;
    final v = h * 60 + mi;
    if (RegExp(r'^(otur|basla|gectim|masaya)').hasMatch(verb)) sitAt ??= v;
    if (RegExp(r'^(kalk|birak|bitir|ara\b|cikt)').hasMatch(verb)) upAt = v;
  }
  int? session;
  if (sitAt != null && upAt != null) {
    var d = upAt - sitAt;
    if (d < 0) d += 12 * 60;
    if (d <= 0) d += 12 * 60;
    if (d > 0 && d <= 12 * 60) session = d;
  }

  // Cümleler → parçalar. Fiil çoğu zaman cümle sonunda: "bugün 1 saat türev, 30 dk paragraf çalışacağım".
  final clauses = <(String, String, bool?, DateTime?, String?)>[];
  var curPlace = place;
  final clauseRe = RegExp(
    r',|\b(?:ondan sonra|daha sonra|sonra|ardindan|bir de|bide|en son|son olarak)\b'
    r'|\bve\s+(?=(?:\d+|bir|iki|uc|dort|bes)\s+(?:tane\s+)?(?:ders|test|saat|dakika)\b)',
  );
  for (final (a, b) in _spans(f0, RegExp(r'[.!?;\n]+'))) {
    final sent = digitize(f0.substring(a, b).trim());
    if (sent.isEmpty) continue;
    final sMode = _futureRe.hasMatch(sent)
        ? true
        : _pastRe.hasMatch(sent)
        ? false
        : null;
    final sDay = dayIn(sent, t0);
    final sPlace = placeIn(sent);
    for (final (ca, cb) in _spans(f0, clauseRe, a, b)) {
      final c = digitize(f0.substring(ca, cb).trim());
      if (c.isEmpty) continue;
      final pl = placeIn(c) ?? sPlace ?? curPlace;
      curPlace = pl;
      clauses.add((c, origOf(ca, cb), sMode, sDay, pl));
    }
  }

  final entries = <DictEntry>[];
  for (final (c, orig, sMode, sDay, pl) in clauses) {
    final day = dayIn(c, t0) ?? sDay;
    final own = _futureRe.hasMatch(c)
        ? true
        : _pastRe.hasMatch(c)
        ? false
        : null;
    final isPlan = own ??
        sMode ??
        (day != null && day.isAfter(t0)
            ? true
            : day != null && day.isBefore(t0)
            ? false
            : mode);
    mode = isPlan;
    if (isPlan) {
      planDay = day ?? planDay ?? t0;
      _planClause(c, orig, planDay, t0, plans, idx, s);
      continue;
    }

    // "din dersinde paragraf çözdüm": okuldaki dersin adı çalışılan ders değil; önce onsuz ara.
    final stripped = c.replaceAll(_schoolLessonRe, ' ');
    var tg = _targetIn(stripped, idx, s);
    if (tg.topic == null && tg.subjectId == null && stripped != c) tg = _targetIn(c, idx, s);
    final e = DictEntry(topicId: tg.topic?.id, subjectId: tg.subjectId)
      ..note = tg.note ?? ''
      ..place = pl ?? (stripped != c || _lessonsIn(c) > 0 && !RegExp(r'\b(?:dershane|dersane|kurs|etut)').hasMatch(c) ? 'okul' : '');
    if (day != null && day.isBefore(t0)) e.day = day;

    e.questions = _first(RegExp(r'(\d+)\s*(?:tane\s*)?(?:(?!ders|saat|dakika|dk|test)[a-z]+\s+)?soru'), c) ?? _first(RegExp(r'soru\w*\s*(\d+)'), c) ?? 0;
    e.correct = _first(RegExp(r'(\d+)\s*(?:tane\s*)?dogru'), c) ?? _first(RegExp(r'dogru\w*\s*(\d+)'), c) ?? 0;
    e.wrong = _first(RegExp(r'(\d+)\s*(?:tane\s*)?yanlis'), c) ?? _first(RegExp(r'yanlis\w*\s*(\d+)'), c) ?? 0;
    if (e.questions == 0 && e.correct + e.wrong > 0) e.questions = e.correct + e.wrong;

    e.minutes = _minutesIn(c);
    e.lessons = _lessonsIn(c);
    e.tests = _first(RegExp(r'(\d+)\s*(?:tane\s*)?(?:yaprak\s*)?(?:test|fasikul)'), c) ?? 0;
    if (e.questions == 0 && e.tests > 0) {
      e.questions = e.tests * questionsPerTest;
      e.questionsEstimated = true;
    }

    final endTime = RegExp(r"\d+\s*'?(?:te|ta|de|da)?\s*(?:bitirdim|birak)").hasMatch(c);
    e.finished =
        !endTime &&
        RegExp(r'\b(bitirdim|bitti|tamamladim|hallettim|tamamen\s+ogrendim)').hasMatch(c) &&
        !RegExp(r'(soru\w*|test\w*|kitab\w*)\s+bitirdim').hasMatch(c);
    e.studying = RegExp(
      r'(calistim|basladim|kaldim|buradayim|devam|ugrastim|tekrar|izledim|izledik|cozdum|yaptim|okudum|dinledim|baktim|tamamladim|hallettim|ettim|ogrendim)',
    ).hasMatch(c);
    e.notDone = _notDoneRe.hasMatch(c);
    if (e.notDone) e.finished = e.studying = false;
    // Okulda süre söylenmediyse: ders sayısı × ders süresi; hiç söylenmediyse 1 ders say.
    if (e.minutes == 0 && !e.notDone && RegExp(r'\bteneffus').hasMatch(c)) {
      e.minutes = 10;
      e.minutesEstimated = true;
    }
    if (e.minutes == 0 && !e.notDone) {
      final n = e.lessons > 0 ? e.lessons : (e.place == 'okul' && e.hasTarget && (e.studying || e.questions > 0) ? 1 : 0);
      if (n > 0) {
        e.lessons = n;
        e.minutes = n * s.settings.lessonMin;
        e.minutesEstimated = true;
      }
    }
    e.addDetail(cleanSpoken(orig));

    // Bağlam: konusuz sayı → önceki kayda; sayısız konu → önceki konusuz kayda.
    final prev = entries.isEmpty ? null : entries.last;
    if (!e.hasTarget && prev != null) {
      prev.questions = prev.questions == 0 ? e.questions : prev.questions;
      prev.correct = prev.correct == 0 ? e.correct : prev.correct;
      prev.wrong = prev.wrong == 0 ? e.wrong : prev.wrong;
      prev.minutes += e.minutes;
      prev.lessons += e.lessons;
      prev.minutesEstimated |= e.minutesEstimated;
      if (prev.questions == 0 && prev.correct + prev.wrong > 0) prev.questions = prev.correct + prev.wrong;
      prev.finished |= e.finished;
      prev.studying |= e.studying;
      continue;
    }
    if (e.hasTarget && prev != null && !prev.hasTarget && prev.hasNumbers && !e.hasNumbers) {
      prev.topicId = e.topicId;
      prev.subjectId = e.subjectId;
      prev.finished |= e.finished;
      continue;
    }
    if (e.hasTarget || e.hasNumbers) entries.add(e);
  }
  // "Yaptım" dediklerin, o günün planındaki uyan maddeye tik atar.
  final ticked = <String>{};
  for (final e in entries) {
    if (e.notDone || !e.hasTarget) continue;
    final d = e.day ?? t0;
    final x = s.picksOn(d).where((x) => !x.closed && !ticked.contains(x.id)).toList();
    final hit = s.pickFor(d, topicId: e.topicId, subjectId: e.subjectId);
    if (hit != null && x.contains(hit)) {
      e.pickId = hit.id;
      ticked.add(hit.id);
    }
  }

  final useful = entries.where((e) => e.useful).toList();
  // Oturma-kalkma süresi: hiç süre söylenmediyse kayıtlara dağıt.
  if (session != null && useful.isNotEmpty && useful.every((e) => e.minutes == 0)) {
    final withQ = useful.where((e) => e.questions > 0 || e.topicId != null).toList();
    final list = withQ.isEmpty ? useful : withQ;
    final per = session ~/ list.length;
    for (final e in list) {
      e.minutes = per;
    }
  } else if (session != null && useful.isEmpty && plans.isEmpty) {
    useful.add(DictEntry()..minutes = session);
  }
  _fillPlanMinutes(plans, s);
  return DictResult([...useful, ...plans.where((e) => e.useful)], sessionMinutes: session);
}

/// Plan cümlesi: virgülle (ve sayı varsa "ve" ile) ayrılan her parça bir seçim olur.
/// [orig]: aynı parçanın söylendiği hâli; her maddeye ayrıntı olarak yazılır.
/// "25 dakika geometri, üçgenler konusunda şu videoyu izleyeceğim" tek madde olur.
void _planClause(String c, String orig, DateTime day, DateTime t0, List<DictEntry> plans, _TopicIndex idx, AppState s) {
  final parts = <String>[];
  final origParts = <String>[];
  final veRe = RegExp(r'\s+ve\s+');
  final oVeRe = RegExp(r'\s+ve\s+', caseSensitive: false);
  final ve = c.split(veRe);
  final oVe = orig.split(oVeRe);
  if (ve.length > 1 && ve.any((x) => RegExp(r'\d').hasMatch(x))) {
    parts.addAll(ve);
    origParts.addAll(oVe.length == ve.length ? oVe : [orig]);
  } else {
    parts.add(c);
    origParts.add(orig);
  }
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i].trim();
    if (part.isEmpty) continue;
    final det = i < origParts.length ? cleanSpoken(origParts[i]) : '';
    final d = dayIn(part, t0) ?? day;
    final tg = _targetIn(part, idx, s);
    final mins = _minutesIn(part);
    final prev = plans.isEmpty ? null : plans.last;
    final near = prev != null && sameDay(prev.day!, d);
    if (tg.topic == null && tg.subjectId == null) {
      if (mins == 0) {
        // "hatta şunları izleyeceğim": önceki maddeye ayrıntı olur.
        if (near) prev.addDetail(det);
        continue;
      }
      // "kimya çalışacağım, 2 saat": süre önceki süresiz plana gider.
      if (near && !prev.minutesGiven) {
        prev
          ..minutes = mins
          ..minutesGiven = true
          ..addDetail(det);
        continue;
      }
      plans.add(DictEntry(plan: true, day: d)
        ..minutes = mins
        ..minutesGiven = true
        ..addDetail(det));
      continue;
    }
    // Aynı konu art arda geldiyse ("kuvvet ve hareket") birleştir.
    if (near && prev.topicId == tg.topic?.id && prev.subjectId == tg.subjectId && prev.note == (tg.note ?? '')) {
      if (mins > 0) {
        prev
          ..minutes = (prev.minutesGiven ? prev.minutes : 0) + mins
          ..minutesGiven = true;
      }
      prev.addDetail(det);
      continue;
    }
    // "Hatta Rehber Matematik kanalından izleyeceğim": aynı derse ek ayrıntı.
    if (near && mins == 0 && tg.topic == null && tg.note == null && prev.subjectId != null &&
        tg.subjectId!.split('-').last == prev.subjectId!.split('-').last && prev.minutesGiven) {
      prev.addDetail(det);
      continue;
    }
    // "25 dakika geometri, üçgenler konusunda…" / "45 dakika, paragraf": önceki madde inceliyor.
    final refines = near &&
        prev.topicId == null &&
        (mins == 0 || !prev.minutesGiven) &&
        (prev.subjectId == null
            ? prev.minutesGiven && prev.note.isEmpty
            : tg.subjectId != null && prev.subjectId!.split('-').last == tg.subjectId!.split('-').last);
    if (refines) {
      prev
        ..topicId = tg.topic?.id
        ..subjectId = tg.subjectId
        ..note = tg.note ?? prev.note
        ..addDetail(det);
      if (mins > 0) {
        prev
          ..minutes = mins
          ..minutesGiven = true;
      }
      continue;
    }
    plans.add(DictEntry(topicId: tg.topic?.id, subjectId: tg.subjectId, plan: true, day: d)
      ..note = tg.note ?? ''
      ..minutes = mins
      ..minutesGiven = mins > 0
      ..addDetail(det));
  }
}

/// Süresi söylenmeyen planlar: o günün boş saatine eşit bölünür (30–120 dk, 15'lik).
void _fillPlanMinutes(List<DictEntry> plans, AppState s) {
  final target = s.hourTargets.target;
  final days = {for (final e in plans) dayOf(e.day!)};
  for (final d in days) {
    final list = [for (final e in plans) if (sameDay(e.day!, d)) e];
    final open = [for (final e in list) if (!e.minutesGiven) e];
    if (open.isEmpty) continue;
    final used = s.picksOn(d).fold<int>(0, (a, x) => a + x.minutes) + list.where((e) => e.minutesGiven).fold<int>(0, (a, e) => a + e.minutes);
    final left = target - used;
    final per = left <= 0 ? 45 : ((left / open.length / 15).round() * 15).clamp(30, 120);
    for (final e in open) {
      e.minutes = per;
    }
  }
}

/// Ayrıştırılan kayıtları uygulamaya yazar; konu durumlarını günceller,
/// "yaptım" denen plan maddelerine tik atar.
int applyDictation(AppState s, DictResult r, {DateTime? at}) {
  final now = at ?? DateTime.now();
  var n = 0;
  for (final e in r.entries) {
    if (e.plan) {
      s.addPick(
        StudyPick(
          id: newId(),
          date: e.day ?? now,
          subjectId: e.subjectId,
          topicId: e.topicId,
          minutes: e.minutes <= 0 ? 60 : e.minutes,
          note: e.note,
          detail: e.detail,
        ),
      );
      n++;
      continue;
    }
    if (e.notDone) continue;
    final d = e.day;
    final when = d != null && !sameDay(d, now) ? DateTime(d.year, d.month, d.day, 20) : now;
    final pick = e.pickId == null ? null : s.picks.where((x) => x.id == e.pickId).firstOrNull;
    if (e.hasNumbers) {
      // Süre söylenmediyse planda ayırdığın süre sayılır.
      var mins = e.minutes;
      if (mins == 0 && pick != null) mins = (pick.minutes - s.pickStats(pick.date).of(pick).minutes).clamp(0, 600);
      s.addLog(
        StudyLog(
          id: newId(),
          date: when,
          topicId: e.topicId,
          subjectId: e.subjectId,
          minutes: mins,
          questions: e.questions,
          correct: e.correct.clamp(0, e.questions == 0 ? e.correct : e.questions),
          wrong: e.wrong.clamp(0, e.questions == 0 ? e.wrong : e.questions),
          place: e.place,
          note: [
            if (e.note.isNotEmpty) e.note,
            if (e.lessons > 0) '${e.lessons} ders',
            if (e.tests > 0) '${e.tests} test',
          ].join(' • '),
        ),
      );
      n++;
      if (pick != null) s.setPickDone(pick, true, minutes: 0);
    } else if (pick != null) {
      s.setPickDone(pick, true);
      n++;
    }
    final t = e.topicId;
    if (t != null) {
      if (e.finished) {
        s.setStatus(t, TopicStatus.done);
      } else if (s.statusOf(t) == TopicStatus.none) {
        s.setStatus(t, TopicStatus.studying);
      }
    }
  }
  return n;
}

// ---------------------------------------------------------------------------
// Söylenen cümleyi not hâline getirme
// ---------------------------------------------------------------------------

/// "yapamadım", "çalışmadım", "izlemedik".
final _notDoneRe = RegExp(r'\w(?:m[ae]d[iu][mk])\b|\b(?:yapamad|bitiremed|yetistiremed|olmadi|firsat\w* olmadi)');

/// [s] içinde [re] ile ayrılan parçaların (başlangıç, bitiş) konumları.
List<(int, int)> _spans(String s, RegExp re, [int from = 0, int? to]) {
  final end = to ?? s.length;
  final out = <(int, int)>[];
  var a = from;
  for (final m in re.allMatches(s.substring(from, end))) {
    out.add((a, from + m.start));
    a = from + m.end;
  }
  out.add((a, end));
  return out;
}

String _cap(String s) {
  if (s.isEmpty) return s;
  final c = s[0];
  final up = c == 'i' ? 'İ' : c == 'ı' ? 'I' : c.toUpperCase();
  return up + s.substring(1);
}

/// Büyük/küçük harf ve İ/ı farkı gözetmeyen kalıp.
String _ci(String w) => w
    .replaceAll('i', '[iİ]')
    .replaceAll('ı', '[ıI]')
    .replaceAll('ş', '[şŞ]')
    .replaceAll('ç', '[çÇ]')
    .replaceAll('ğ', '[ğĞ]')
    .replaceAll('ö', '[öÖ]')
    .replaceAll('ü', '[üÜ]');

RegExp _wordsRe(List<String> words) =>
    RegExp('(?<![\\p{L}\\d])(?:${words.map(_ci).join('|')})(?![\\p{L}\\d])', caseSensitive: false, unicode: true);

/// Konuşmadaki dolgu sözler ve zaman sözleri (gün/süre ayrıca gösteriliyor).
final _fillerRe = _wordsRe([
  'anladın mı', 'anladin mi', 'tamam mı', 'değil mi', 'biliyor musun', 'diyorum ki', 'diyelim ki', 'ne bileyim',
  'kanka', 'kanki', 'kardeşim', 'abi', 'abla', 'hocam', 'şey', 'şeyi', 'yani', 'hani', 'işte', 'mesela', 'hatta',
  'falan', 'filan', 'felan', 'böyle', 'şöyle', 'şimdi', 'bak', 'ee+', 'ı+h*', 'hı+m*', 'hmm+', 'eh', 'öhm', 'aa+', 'evet', 'tamam',
  'bugün', 'yarın', 'bu akşam', 'akşam', 'sabah', 'öğlen', 'öğleden sonra', 'gece', 'ilk önce', 'önce', 'ilk olarak',
  'ondan sonra', 'daha sonra', 'sonra', 'ardından', 'en son', 'son olarak', 'bir de', 'bide',
  'pazartesi', 'salı', 'çarşamba', 'perşembe', 'cuma', 'cumartesi', 'pazar',
  'olsun', 'planlıyorum', 'düşünüyorum', 'kadar', 'yaklaşık', 'aşağı yukarı', 'tahminen',
]);

const _numWords =
    'bir|iki|üç|dört|beş|altı|yedi|sekiz|dokuz|on|yirmi|otuz|kırk|elli|altmış|yetmiş|seksen|doksan|yüz';

/// "25 dakika", "bir buçuk saat", "yarım saat", "kırk beş dakikalık".
final _durationRe = RegExp(
  '(?<![\\p{L}\\d])(?:(?:\\d+|(?:${_ci(_numWords)})(?:\\s+(?:${_ci(_numWords)}))*)\\s*(?:${_ci('buçuk')}\\s*)?|${_ci('yarım')}\\s*)'
  '(?:${_ci('saat')}|${_ci('dakika')}|${_ci('dakka')}|dk)\\p{L}*(?:\\s+${_ci('buçuk')})?',
  caseSensitive: false,
  unicode: true,
);

/// Gelecek zaman 1. tekil/çoğul → emir: "izleyeceğim" → "izle", "çözcem" → "çöz".
const _futureSuffixes = [
  'yacağım', 'yeceğim', 'yacağız', 'yeceğiz', 'acağım', 'eceğim', 'acağız', 'eceğiz',
  'yacaz', 'yecez', 'yacam', 'yecem', 'acam', 'ecem', 'ıcam', 'icem', 'ucam', 'ücem', 'cam', 'cem', 'caz', 'cez',
];

String _imperative(String w) {
  final lw = w.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
  for (final suf in _futureSuffixes) {
    if (lw.length < suf.length + 2 || !lw.endsWith(suf)) continue;
    var st = lw.substring(0, lw.length - suf.length);
    final colloquial = !suf.contains('ğ') && !suf.startsWith(RegExp('[aey]'));
    if (st.length > 2 && st.endsWith('y') && 'aeıioöuü'.contains(st[st.length - 2])) st = st.substring(0, st.length - 1);
    final vowels = RegExp('[aeıioöuü]').allMatches(st).toList();
    if (vowels.isEmpty) return w;
    if (colloquial) {
      // "izlicem" → izl → izle; "izliycem" → izli → izle; "bekliycem" → bekle; "toplicam" → topla.
      final raised = st.length > 3 && RegExp('[lnr][ıi]\$').hasMatch(st);
      final ref = raised && vowels.length > 1 ? vowels[vowels.length - 2] : vowels.last;
      final harmony = 'aıou'.contains(st[ref.start]) ? 'a' : 'e';
      if (raised) {
        st = '${st.substring(0, st.length - 1)}$harmony';
      } else if (RegExp('[^aeıioöuü][lnr]\$').hasMatch(st)) {
        st = '$st$harmony';
      }
    }
    if (st == 'ed') st = 'et';
    if (st == 'gid') st = 'git';
    if (st.endsWith(' ed')) st = '${st.substring(0, st.length - 2)}et';
    return st;
  }
  return w;
}

/// Söylenen bir parçayı not hâline getirir: dolgu sözleri, gün ve süreyi atar,
/// "izleyeceğim" → "izle" yapar. Tek kelime kalırsa (yalnız ders adı) boş döner.
String cleanSpoken(String text) {
  var t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return '';
  t = t.replaceAll(_durationRe, ' ');
  // "çalışmak istiyorum" → "çalış", "izlemeyi düşünüyorum" → "izle".
  t = t.replaceAllMapped(
    RegExp('(\\p{L}{2,}?)(?:mak|mek|mayı|meyi)\\s+(?:${_ci('istiyorum')}|${_ci('isterim')}|${_ci('düşünüyorum')}|${_ci('planlıyorum')})',
        caseSensitive: false, unicode: true),
    (m) => m[1]!,
  );
  t = t.replaceAll(_fillerRe, ' ');
  t = t.replaceAllMapped(RegExp(r'\p{L}+', unicode: true), (m) => _imperative(m[0]!));
  t = t
      .replaceAllMapped(RegExp(r'\s+([,.;:!?])'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'([,;:])\1+'), (m) => m[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[\s,.;:!?\-–]+|[\s,;:\-–]+$'), '')
      .replaceAll(RegExp('^(?:${_ci('ve')}|${_ci('ile')}|${_ci('de')}|${_ci('da')}|ya)\\s+', caseSensitive: false), '')
      .replaceAll(RegExp('\\s+(?:${_ci('ve')}|ya|${_ci('de')}|${_ci('da')})\$', caseSensitive: false), '')
      .trim();
  if (t.split(' ').where((w) => RegExp(r'\p{L}{2,}|\d', unicode: true).hasMatch(w)).length < 2) return '';
  return t;
}

/// Maddenin türü: söylenene göre video / soru / tekrar / konu / deneme.
({String icon, String label})? activityOf(String text) {
  final f = fold(text);
  if (RegExp(r'deneme').hasMatch(f)) return (icon: '📝', label: 'Deneme');
  if (RegExp(r'video|izle|youtube|kanal|dinle').hasMatch(f)) return (icon: '🎬', label: 'Video');
  if (RegExp(r'soru|test|coz|fasikul').hasMatch(f)) return (icon: '✍️', label: 'Soru');
  if (RegExp(r'tekrar|gozden gecir|hatirla').hasMatch(f)) return (icon: '🔁', label: 'Tekrar');
  if (RegExp(r'\boku|not cikar|ozet|konu anlatim|defter|ezber').hasMatch(f)) return (icon: '📖', label: 'Konu');
  return null;
}

/// Serbest bir satırdan ders ve konu: "Fizik → Newton konu tekrarı", "Kimya → Hız".
/// [exam] verilirse önce o sınavın konularına bakılır (11. sınıf → AYT).
({String? subjectKey, Topic? topic, String? hintSubjectId, String? label}) matchStudyText(
  AppState s,
  String text, {
  String? exam,
}) {
  final f = fold(text);
  final words = _tokens(f);
  String? sk;
  for (final w in words) {
    for (final e in _subjectWords.entries) {
      if (w == e.key || (e.key.length >= 5 && w.startsWith(e.key))) {
        sk ??= e.value;
      }
    }
  }
  // Paragraf kitabının bölüm adları.
  for (final (k, id) in _paragrafBook) {
    if (f.contains(k) && s.curriculum.topicById[id] != null) {
      return (subjectKey: 'tur', topic: s.curriculum.topicById[id], hintSubjectId: null, label: null);
    }
  }
  final idx = _TopicIndex(s);
  final topicWords = [
    for (final w in words)
      if (!_subjectWords.containsKey(w)) w,
  ];
  Topic? t;
  if (exam != null) t = idx.find(topicWords, subjectKey: sk, exam: exam);
  t ??= idx.find(topicWords, subjectKey: sk);
  // Ders belliyse gevşek arama: tek bir sözcük tutsa da olur ("Kimya → Hız", "Biyoloji → Kemik Doku").
  if (t == null && sk != null) {
    var best = 0;
    for (final ex in [?exam, null]) {
      for (final (cand, toks) in idx.items) {
        final sid = cand.unit.subject.id;
        if (!sid.endsWith('-$sk') || (ex != null && !sid.startsWith(ex))) continue;
        final hit = toks.where((k) => topicWords.any((w) => !_noiseRe.hasMatch(w) && _stemMatch(w, k))).length;
        if (hit > best) {
          best = hit;
          t = cand;
        }
      }
      if (t != null) break;
    }
  }
  if (t == null) {
    for (final w in topicWords) {
      for (final e in _hints.entries) {
        if (_labelOnly.contains(e.key)) continue;
        if (_stemMatch(w, e.key)) {
          return (
            subjectKey: sk ?? e.value.$1.split('-').last,
            topic: null,
            hintSubjectId: e.value.$1,
            label: e.value.$2,
          );
        }
      }
    }
  }
  return (subjectKey: sk, topic: t, hintSubjectId: null, label: null);
}

/// Paragraf soru kitaplarındaki bölüm adları → müfredat konusu (sıra önemli: özelden genele).
const _paragrafBook = [
  ('diyalog', 'tyt-tur-0-paragrafta-yapi-giris-gelisme-sonuc-cuml'),
  ('bosluk', 'tyt-tur-0-paragrafta-yapi-giris-gelisme-sonuc-cuml'),
  ('paragrafta yapi', 'tyt-tur-0-paragrafta-yapi-giris-gelisme-sonuc-cuml'),
  ('cumle ekle', 'tyt-tur-0-paragrafta-yapi-giris-gelisme-sonuc-cuml'),
  ('anlatim bicim', 'tyt-tur-0-paragrafta-anlatim-bicimleri-ve-dusuncey'),
  ('dusunceyi gelistir', 'tyt-tur-0-paragrafta-anlatim-bicimleri-ve-dusuncey'),
  ('yardimci dusunce', 'tyt-tur-0-paragrafta-yardimci-dusunce'),
  ('ana dusunce', 'tyt-tur-0-paragrafta-ana-dusunce-ve-konu'),
  ('metne bagli', 'tyt-tur-0-paragrafta-ana-dusunce-ve-konu'),
  ('coklu soru', 'tyt-tur-0-paragrafta-ana-dusunce-ve-konu'),
  ('paragraf ozel', 'tyt-tur-0-paragrafta-ana-dusunce-ve-konu'),
  ('soz obek', 'tyt-tur-0-soz-obeklerinde-anlam-deyim-atasozu-ikil'),
  ('sozcukte anlam', 'tyt-tur-0-sozcukte-anlam'),
  ('cumlede anlam', 'tyt-tur-0-cumlede-anlam'),
  ('cumle yorum', 'tyt-tur-0-cumle-yorumu-ve-kavramlar'),
  ('grafik okuma', 'tyt-tur-0-gorsel-tablo-grafik-okuma-beceri-temelli'),
  ('tablo okuma', 'tyt-tur-0-gorsel-tablo-grafik-okuma-beceri-temelli'),
];
