import 'package:cakir/models.dart';
import 'package:cakir/screens/day_journal.dart' show logTimeline, tableRange;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('birlikte kaydedilen bölümler arka arkaya dizilir', () {
    final t = DateTime(2026, 12, 27, 15, 0);
    final logs = [
      StudyLog(id: 'a', date: t, minutes: 7),
      StudyLog(id: 'b', date: t.add(const Duration(milliseconds: 1)), minutes: 6),
      StudyLog(id: 'c', date: t.add(const Duration(milliseconds: 2)), minutes: 20),
      StudyLog(id: 'd', date: DateTime(2026, 12, 27, 10, 0), minutes: 30),
    ];
    final tl = logTimeline(logs);
    expect(tl.map((e) => e.$1.id).toList(), ['d', 'a', 'b', 'c']);
    expect(tl[0].$2, DateTime(2026, 12, 27, 9, 30));
    // c: 14:40–15:00, b: 14:34–14:40, a: 14:27–14:34
    expect(tl[3].$2, DateTime(2026, 12, 27, 14, 40, 0, 2));
    expect(tl[2].$3, tl[3].$2);
    expect(tl[1].$3, tl[2].$2);
    expect(tl[1].$2.minute, 27);
  });

  test('tablo aralıkları: gün, hafta (Pzt–Pz ya da Cmt–Cum), ay', () {
    final d = DateTime(2026, 12, 27); // Pazar
    expect(tableRange(d, 0), (d, d));
    expect(tableRange(d, 1), (DateTime(2026, 12, 21), DateTime(2026, 12, 27)));
    // Hafta cumartesiden: pazar, cumartesi başlayan haftanın ikinci günü.
    expect(tableRange(d, 1, weekStart: DateTime.saturday), (DateTime(2026, 12, 26), DateTime(2027, 1, 1)));
    expect(tableRange(DateTime(2026, 12, 25), 1, weekStart: DateTime.saturday), (DateTime(2026, 12, 19), DateTime(2026, 12, 25)));
    expect(tableRange(d, 2), (DateTime(2026, 12, 1), DateTime(2026, 12, 31)));
  });
}
