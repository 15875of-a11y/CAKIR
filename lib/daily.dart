// Günün asgarisi: hiçbir şey yapamadığın günde bile yapılacak sabit iş.
// Paragraf (soru + dakika aralığı) ve geometri (dakika aralığı); kitap okuma isteğe bağlı.
import 'models.dart';
import 'state.dart';
import 'util.dart';

class DailyMinCfg {
  DailyMinCfg({
    this.parMinQ = 20,
    this.parMaxQ = 30,
    this.parMinM = 30,
    this.parMaxM = 45,
    this.geoMinM = 30,
    this.geoMaxM = 45,
    this.read = false,
    this.readMinP = 20,
    this.readMaxP = 30,
    this.showAtStart = true,
  });

  int parMinQ, parMaxQ, parMinM, parMaxM, geoMinM, geoMaxM;
  bool read;

  /// İki günde okunacak sayfa aralığı.
  int readMinP, readMaxP;
  bool showAtStart;

  /// Hiçbir aralık yarım saatin altına inmez.
  static const floorMinutes = 30;

  factory DailyMinCfg.fromJson(Map<String, dynamic>? j) {
    if (j == null) return DailyMinCfg();
    int i(String k, int d) => ((j[k] ?? d) as num).toInt();
    return DailyMinCfg(
      parMinQ: i('pq0', 20),
      parMaxQ: i('pq1', 30),
      parMinM: i('pm0', 30),
      parMaxM: i('pm1', 45),
      geoMinM: i('gm0', 30),
      geoMaxM: i('gm1', 45),
      read: (j['rd'] ?? false) as bool,
      readMinP: i('rp0', 20),
      readMaxP: i('rp1', 30),
      showAtStart: (j['st'] ?? true) as bool,
    );
  }

  Map<String, dynamic> toJson() => {
        'pq0': parMinQ,
        'pq1': parMaxQ,
        'pm0': parMinM,
        'pm1': parMaxM,
        'gm0': geoMinM,
        'gm1': geoMaxM,
        if (read) 'rd': true,
        'rp0': readMinP,
        'rp1': readMaxP,
        if (!showAtStart) 'st': false,
      };

  int get floorTotal => parMinM + geoMinM;
  int get ceilTotal => parMaxM + geoMaxM;
}

const _geoUnits = {'Geometrik Şekiller', 'Eşlik ve Benzerlik', 'Analitik İnceleme'};
final _geoWords = RegExp(r'üçgen|dörtgen|çokgen|çember|daire|pisagor|tales|öklid|katı cisim|prizma|piramit|koni|silindir|küre|analitik', caseSensitive: false);

bool isGeometryLog(AppState s, StudyLog l) {
  final t = l.topicId == null ? null : s.curriculum.topicById[l.topicId];
  if (t == null) return (l.subjectId ?? '').contains('mat') && fold(l.note).contains('geometri');
  if (!t.unit.subject.id.contains('mat')) return false;
  return _geoUnits.contains(t.unit.name) || _geoWords.hasMatch(t.name);
}

/// Paragraf kitabındaki bölümler (sözcükte / cümlede anlam dahil) paragraf sayılır.
const paragraphTopicIds = {
  'tyt-tur-0-sozcukte-anlam',
  'tyt-tur-0-soz-obeklerinde-anlam-deyim-atasozu-ikil',
  'tyt-tur-0-cumlede-anlam',
  'tyt-tur-0-cumle-yorumu-ve-kavramlar',
  'tyt-tur-0-gorsel-tablo-grafik-okuma-beceri-temelli',
};

bool isParagraphTopic(String? id) => id != null && (id.contains('paragraf') || paragraphTopicIds.contains(id));

bool isParagraph(StudyLog l) => isParagraphTopic(l.topicId) || (l.topicId == null && fold(l.note).contains('paragraf'));

/// Bugünkü durum.
class DailyMinStatus {
  DailyMinStatus({required this.parQ, required this.parM, required this.geoM, required this.geoQ, required this.read2});
  final int parQ, parM, geoM, geoQ;

  /// Son iki günde okunan sayfa.
  final int read2;
}

extension DailyMinState on AppState {
  DailyMinCfg get dmin => settings.dailyMin;

  DailyMinStatus dailyMinStatus([DateTime? day]) {
    final d = dayOf(day ?? DateTime.now());
    var pq = 0, pm = 0, gm = 0, gq = 0;
    for (final l in logs) {
      if (!sameDay(l.date, d)) continue;
      if (isParagraph(l)) {
        pq += l.questions;
        pm += l.minutes;
      } else if (isGeometryLog(this, l)) {
        gm += l.minutes;
        gq += l.questions;
      }
    }
    final r = (readPages[dayKey(d)] ?? 0) + (readPages[dayKey(addDays(d, -1))] ?? 0);
    return DailyMinStatus(parQ: pq, parM: pm, geoM: gm, geoQ: gq, read2: r);
  }
}

String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
