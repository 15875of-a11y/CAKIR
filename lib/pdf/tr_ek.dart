// Türkçe ekler: sayılara ve özel adlara kesme işaretiyle doğru ek ("81'inde", "Kimya'ya", "%64'ü").

const _ones = ['sıfır', 'bir', 'iki', 'üç', 'dört', 'beş', 'altı', 'yedi', 'sekiz', 'dokuz'];
const _tens = ['', 'on', 'yirmi', 'otuz', 'kırk', 'elli', 'altmış', 'yetmiş', 'seksen', 'doksan'];

/// Sayının okunuşundaki son sözcük.
String lastWordOf(int n) {
  n = n.abs();
  if (n % 10 != 0 || n == 0) return _ones[n % 10];
  if (n % 100 != 0) return _tens[n % 100 ~/ 10];
  if (n % 1000 != 0) return 'yüz';
  if (n % 1000000 != 0) return 'bin';
  return 'milyon';
}

enum Ek {
  /// -i: 64'ü, Kimya'yı
  i,

  /// -e: 5'e, Kimya'ya
  e,

  /// -de: 3'te, Fizik'te
  de,

  /// -den: 3'ten, Fizik'ten
  den,

  /// -in: Deniz'in, Kimya'nın
  nin,

  /// -si (iyelik): 6'sı, 3'ü
  si,

  /// -sinde: 81'inde, 6'sında
  sinde,

  /// -sini: 7'sini, 4'ünü
  sini,
}

const _vowels = 'aeıioöuü';
const _hard = 'fstkçşhp';

/// [word] sözcüğüne gelecek ek (kesme işareti olmadan).
String ekFor(String word, Ek ek) {
  final w = word.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
  var v = 'e';
  for (var i = w.length - 1; i >= 0; i--) {
    if (_vowels.contains(w[i]) || w[i] == 'â' || w[i] == 'î' || w[i] == 'û') {
      v = w[i] == 'â' ? 'a' : (w[i] == 'î' ? 'i' : (w[i] == 'û' ? 'u' : w[i]));
      break;
    }
  }
  final back = 'aıou'.contains(v);
  final a = back ? 'a' : 'e';
  final i = switch (v) { 'a' || 'ı' => 'ı', 'e' || 'i' => 'i', 'o' || 'u' => 'u', _ => 'ü' };
  final last = w.isEmpty ? 'e' : w[w.length - 1];
  final open = _vowels.contains(last) || 'âîû'.contains(last);
  final d = _hard.contains(last) ? 't' : 'd';
  return switch (ek) {
    Ek.i => '${open ? 'y' : ''}$i',
    Ek.e => '${open ? 'y' : ''}$a',
    Ek.de => '$d$a',
    Ek.den => '$d${a}n',
    Ek.nin => '${open ? 'n' : ''}${i}n',
    Ek.si => '${open ? 's' : ''}$i',
    Ek.sinde => '${open ? 's' : ''}${i}nd$a',
    Ek.sini => '${open ? 's' : ''}${i}n$i',
  };
}

/// "81'inde" (sayı binlik noktalı yazılır).
String nEk(int n, Ek ek) => '${_dots(n)}\'${ekFor(lastWordOf(n), ek)}';

/// "%64'ü"
String pEk(double ratio, Ek ek) {
  final n = (ratio * 100).round();
  return '%$n\'${ekFor(lastWordOf(n), ek)}';
}

/// "Kimya'ya", "Deniz'in"
String wEk(String name, Ek ek) => '$name\'${ekFor(name.trim().split(' ').last, ek)}';

String _dots(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}
