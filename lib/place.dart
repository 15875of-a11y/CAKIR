import 'util.dart';

/// Çalışılan yer. Kayıtta kısa anahtar tutulur.
class Place {
  const Place(this.key, this.label, this.icon);
  final String key, label, icon;
}

const places = [
  Place('okul', 'Okul', '🏫'),
  Place('ev', 'Ev', '🏠'),
  Place('dershane', 'Dershane', '🏢'),
  Place('kurs', 'Kurs/Etüt', '📚'),
  Place('kutuphane', 'Kütüphane', '📖'),
];

Place? placeOf(String key) {
  for (final p in places) {
    if (p.key == key) return p;
  }
  return null;
}

/// Katlanmış (fold) cümlede geçen yer: "okulda", "evde", "dershanede", "kursta", "etütte", "kütüphanede".
/// "okul sonrası evde" gibi iki yer geçerse sondaki sayılır (o an anlatılan yer).
String? placeIn(String folded) {
  final re = RegExp(
    r'\b(?:(okul\w*|sinifta|siniftay\w*|teneffus\w*|bos\s+ders\w*)|(dershane\w*|dersane\w*)|(kurs\w*|etut\w*|ozel\s+ders\w*)|(kutuphane\w*)|(evde\w*|evden|odamda|eve\s+gel\w*))\b',
  );
  String? last;
  for (final m in re.allMatches(folded)) {
    // "okul notu", "okula gidiyorum" gibi çalışma yeri olmayanlar
    if (RegExp(r'^okul\s*(?:not|sinav)').hasMatch(folded.substring(m.start))) continue;
    last = m.group(1) != null
        ? 'okul'
        : m.group(2) != null
        ? 'dershane'
        : m.group(3) != null
        ? 'kurs'
        : m.group(4) != null
        ? 'kutuphane'
        : 'ev';
  }
  return last;
}

/// Saat dilimine göre tahmin: hafta içi 08:00–15:30 okul.
String guessPlace(DateTime t) {
  final m = t.hour * 60 + t.minute;
  if (t.weekday <= 5 && m >= 8 * 60 && m <= 15 * 60 + 30) return 'okul';
  return 'ev';
}

String placeLabel(String key) {
  final p = placeOf(key);
  return p == null ? '' : '${p.icon} ${p.label}';
}

bool isSchool(String key) => fold(key) == 'okul';
