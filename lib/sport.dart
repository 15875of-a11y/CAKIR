// Spor: evde kısa yağ yakımı / karın-yan devresi, antrenman kayıtları ve vücut ölçümleri.
import 'package:material_ui/material_ui.dart';

class Exercise {
  const Exercise(this.id, this.name, this.icon, {this.seconds, this.reps, this.perSide = false, required this.tip, required this.works});
  final String id;
  final String name;
  final IconData icon;

  /// Süreli hareket (sn) ya da tekrarlı (adet).
  final int? seconds, reps;
  final bool perSide;
  final String tip;

  /// Çalışan bölge.
  final String works;

  String get target => seconds != null ? '$seconds sn' : '$reps tekrar${perSide ? ' / taraf' : ''}';
}

const exercises = <Exercise>[
  Exercise('plank', 'Plank', Icons.horizontal_rule_rounded,
      seconds: 30, tip: 'Dirsekler omuzların altında, baştan topuğa düz çizgi. Kalça düşmesin, karnı içeri çek, nefesi tutma.', works: 'Tüm karın, bel'),
  Exercise('yan-sag', 'Yan plank (sağ)', Icons.east_rounded,
      seconds: 25, tip: 'Sağ dirsek omuz altında, kalçayı yukarı it. Vücut yana bakan düz bir tahta gibi.', works: 'Sağ yan karın (oblik)'),
  Exercise('yan-sol', 'Yan plank (sol)', Icons.west_rounded,
      seconds: 25, tip: 'Sol dirsek omuz altında, kalçayı yukarı it. Zorlanırsan alttaki dizi yere koy.', works: 'Sol yan karın (oblik)'),
  Exercise('orumcek', 'Örümcek plank', Icons.pest_control_rounded,
      reps: 10, perSide: true, tip: 'Plank pozisyonunda dizini yandan aynı taraftaki dirseğe getir, geri götür; sonra öbür taraf.', works: 'Yan karın, kalça'),
  Exercise('climber', 'Dağ tırmanışı', Icons.terrain_rounded,
      seconds: 30, tip: 'Şınav pozisyonunda dizleri sırayla göğse çek. Hızlı ama kalça zıplamasın.', works: 'Karın + nabız (yağ yakımı)'),
  Exercise('bisiklet', 'Bisiklet mekik', Icons.pedal_bike_rounded,
      reps: 20, tip: 'Sırt üstü, eller kulak yanında. Dirseği karşı dize götür, boynu çekme.', works: 'Yan karın, alt karın'),
  Exercise('bacak', 'Bacak kaldırma', Icons.height_rounded,
      reps: 12, tip: 'Sırt üstü, bel yere yapışık. Bacakları düz kaldır, yavaş indir, yere değdirme.', works: 'Alt karın'),
];

Exercise exerciseById(String id) => exercises.firstWhere((e) => e.id == id);

class Routine {
  const Routine(this.id, this.name, this.blurb, this.ids, {this.rounds = 1, this.rest = 15});
  final String id, name, blurb;
  final List<String> ids;
  final int rounds, rest;

  /// Yaklaşık süre (sn): tekrarlı hareket ~2 sn/tekrar.
  int get seconds {
    var one = 0;
    for (final id in ids) {
      final e = exerciseById(id);
      one += (e.seconds ?? (e.reps! * (e.perSide ? 2 : 1) * 2)) + rest;
    }
    return one * rounds;
  }

  int get minutes => (seconds / 60).round();
}

const routines = <Routine>[
  Routine('mini', 'Mini', 'Vaktin yokken: tek tur, ders arası bile olur.', ['plank', 'yan-sag', 'yan-sol', 'orumcek', 'climber']),
  Routine('std', 'Standart', 'İki tur plank + yanlar + nabız.', ['plank', 'yan-sag', 'yan-sol', 'orumcek', 'climber'], rounds: 2),
  Routine('tam', 'Tam', 'Üç tur, tüm hareketler. Haftada 2–3 kez yeter.', ['plank', 'yan-sag', 'yan-sol', 'orumcek', 'climber', 'bisiklet', 'bacak'], rounds: 3),
];

class SportLog {
  SportLog({required this.id, required this.date, required this.routine, required this.seconds, required this.steps, required this.total});
  final String id;
  final DateTime date;
  final String routine;
  final int seconds, steps, total;

  factory SportLog.fromJson(Map<String, dynamic> j) => SportLog(
        id: j['id'] as String,
        date: DateTime.parse(j['d'] as String),
        routine: (j['r'] ?? '') as String,
        seconds: (j['s'] ?? 0) as int,
        steps: (j['n'] ?? 0) as int,
        total: (j['t'] ?? 0) as int,
      );

  Map<String, dynamic> toJson() => {'id': id, 'd': date.toIso8601String(), 'r': routine, 's': seconds, 'n': steps, 't': total};
}

/// Vücut ölçümü (senin yükleyeceğin veriler): kilo, bel, yağ oranı; hepsi isteğe bağlı.
class BodyLog {
  BodyLog({required this.id, required this.date, this.kg, this.waist, this.fat, this.note = ''});
  final String id;
  final DateTime date;
  final double? kg, waist, fat;
  final String note;

  factory BodyLog.fromJson(Map<String, dynamic> j) => BodyLog(
        id: j['id'] as String,
        date: DateTime.parse(j['d'] as String),
        kg: (j['kg'] as num?)?.toDouble(),
        waist: (j['w'] as num?)?.toDouble(),
        fat: (j['f'] as num?)?.toDouble(),
        note: (j['no'] ?? '') as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'd': date.toIso8601String(),
        if (kg != null) 'kg': kg,
        if (waist != null) 'w': waist,
        if (fat != null) 'f': fat,
        if (note.isNotEmpty) 'no': note,
      };
}

/// "2026-12-01 72,4 84" / "1.12.2026;72.4;84;18" satırlarını okur: tarih, kilo, bel, yağ %.
List<({DateTime date, double? kg, double? waist, double? fat})> parseBodyLines(String text) {
  final out = <({DateTime date, double? kg, double? waist, double? fat})>[];
  for (final raw in text.split(RegExp(r'[\r\n]+'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    DateTime? d;
    var rest = line;
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(line);
    final tr = RegExp(r'^(\d{1,2})[./](\d{1,2})[./](\d{4})').firstMatch(line);
    if (iso != null) {
      d = DateTime(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
      rest = line.substring(iso.end);
    } else if (tr != null) {
      d = DateTime(int.parse(tr[3]!), int.parse(tr[2]!), int.parse(tr[1]!));
      rest = line.substring(tr.end);
    }
    if (d == null) continue;
    final nums = [for (final m in RegExp(r'\d+(?:[.,]\d+)?').allMatches(rest)) double.parse(m[0]!.replaceAll(',', '.'))];
    if (nums.isEmpty) continue;
    out.add((date: d, kg: nums.isNotEmpty ? nums[0] : null, waist: nums.length > 1 ? nums[1] : null, fat: nums.length > 2 ? nums[2] : null));
  }
  return out;
}
