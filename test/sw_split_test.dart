import 'package:cakir/models.dart';
import 'package:cakir/sw_split.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

DateTime t(int day, int h, int m) => DateTime(2026, 12, day, h, m);

void main() {
  // Pazartesi 28 Aralık 2026, Salı 29 Aralık.
  final mon = DateTime(2026, 12, 28), tue = DateTime(2026, 12, 29);

  test('gece yarısını geçen tek bölüm: pazartesi 21:05 – salı 00:20 → 175 + 20 dk', () {
    final pcs = splitSession([(t(28, 21, 5), t(29, 0, 20))], [195]);
    expect(pcs.length, 2);
    expect(pcs[0].day, mon);
    expect(pcs[0].minutes, 175);
    expect(pcs[0].end, DateTime(2026, 12, 29).subtract(const Duration(milliseconds: 1)));
    expect(pcs[1].day, tue);
    expect(pcs[1].minutes, 20);
    expect(pcs[1].end, t(29, 0, 20));
    // soru sayıları uzun parçaya
    expect(pcs[0].main, isTrue);
    expect(pcs[1].main, isFalse);
    expect(crossesMidnight([(t(28, 21, 5), t(29, 0, 20))]), isTrue);
    expect(crossesMidnight([(t(28, 21, 5), t(29, 0, 0))]), isFalse);
  });

  test('molalı iki bölüm: mola gerçek saatlere göre hesaba katılır', () {
    // 20:00–21:00 çalıştı, mola, 23:30–00:30 çalıştı. Bölümler 60 + 60 dk.
    final runs = [(t(28, 20, 0), t(28, 21, 0)), (t(28, 23, 30), t(29, 0, 30))];
    final pcs = splitSession(runs, [60, 60]);
    expect([for (final p in pcs) (p.seg, p.day, p.minutes)], [(0, mon, 60), (1, mon, 30), (1, tue, 30)]);
    expect(pcs[0].end, t(28, 21, 0));
    final per = minutesPerDay(pcs);
    expect(per, [(mon, 90), (tue, 30)]);
  });

  test('hepsi başladığı güne / bittiği güne', () {
    final runs = [(t(28, 22, 0), t(29, 1, 0))];
    final start = splitSession(runs, [100, 80], mode: SwDayMode.start);
    expect(start.every((p) => p.day == mon && p.main), isTrue);
    expect(start.every((p) => p.end.day == 28), isTrue);
    expect(start.fold<int>(0, (a, p) => a + p.minutes), 180);
    // gün dışına taşan ikinci bölüm günün sonunda biter
    expect(start.last.end.hour, 23);
    expect(start.last.end.minute, 59);

    final end = splitSession(runs, [100, 80], mode: SwDayMode.end);
    expect(end.every((p) => p.day == tue), isTrue);
    expect(end.every((p) => p.end.day == 29), isTrue);
    expect(end.last.end, t(29, 1, 0));
  });

  test('gece yarısını geçmeyen oturum aynen kalır; bölüm dakikaları orana göre yerleşir', () {
    final pcs = splitSession([(t(28, 14, 0), t(28, 15, 30))], [30, 60]);
    expect([for (final p in pcs) (p.day, p.minutes, p.end)], [(mon, 30, t(28, 14, 30)), (mon, 60, t(28, 15, 30))]);
  });

  test('dakika dağıtımı toplamı korur', () {
    expect(distributeMinutes(10, [1, 1, 1]).fold<int>(0, (a, b) => a + b), 10);
    expect(distributeMinutes(7, [0, 0]), [7, 0]);
    expect(distributeMinutes(195, [175, 20]), [175, 20]);
  });

  test('kronometre: duvar saati aralıkları tutulur, yalnız bugünkü kısım bugüne sayılır', () {
    final s = makeTestState();
    s.swToggle();
    expect(s.swRuns.length, 1);
    expect(s.swRunning, isTrue);
    s.swToggle();
    expect(s.swRuns.length, 2);
    s.swReset();
    expect(s.swRuns, isEmpty);

    // Pazartesi 21:00 başladı, salı 00:20 durdu (3 sa 20 dk).
    s.swRuns.addAll([t(28, 21, 0), t(29, 0, 20)]);
    s.swAcc = 200 * 60;
    s.swAt = t(29, 0, 20);
    expect(s.swSecondsOn(mon), 180 * 60);
    expect(s.swSecondsOn(tue), 20 * 60);
    expect(s.swBegan, t(28, 21, 0));

    // yedekte saklanır
    final j = s.toJson();
    final s2 = makeTestState()..importBackup(s.exportBackup());
    expect((j['sw'] as Map)['r'], isNotNull);
    expect(s2.swRuns, [t(28, 21, 0), t(29, 0, 20)]);
  });

  test('eski sürümde başlamış kronometre: başlangıç eldekilerden çıkarılır', () {
    final s = makeTestState();
    final st = DateTime.now().subtract(const Duration(hours: 2));
    s.swStart = st;
    s.swAcc = 0;
    expect(s.swRuns, isEmpty);
    expect(s.swBegan!.difference(st).inSeconds.abs() <= 1, isTrue);
    s.swToggle(); // duraklat: aralıklar eldekilerle başlatılır
    expect(s.swRuns.length, 2);
    expect(s.swRuns.first.difference(st).inSeconds.abs() <= 1, isTrue);
  });

  test('kaydı düzelt: eski kayıt silinir, gün gün yenileri eklenir', () {
    final s = makeTestState();
    final topic = s.curriculum.exams.last.subjects.first.topics.first;
    final old = StudyLog(id: 'x1', date: t(29, 0, 20), topicId: topic.id, minutes: 195, questions: 40, correct: 30, wrong: 5);
    s.addLog(old);
    expect(s.logsOn(tue).length, 1);
    final pcs = splitSession([(t(28, 21, 5), t(29, 0, 20))], [195]);
    s.replaceLogs(['x1'], [
      for (final p in pcs)
        StudyLog(id: 'n${p.minutes}', date: p.end, topicId: topic.id, minutes: p.minutes, questions: p.main ? 40 : 0),
    ]);
    expect(s.logsOn(mon).single.minutes, 175);
    expect(s.logsOn(mon).single.questions, 40);
    expect(s.logsOn(tue).single.minutes, 20);
    expect(s.deleted.containsKey('x1'), isTrue);
    expect(s.statsOf(topic.id).minutes, 195);
  });
  test('fitRuns: ±dk düzeltmeleri saate yansır', () {
    // 2 sn basılı kaldı ama +15 dk eklendi → başlangıç 15 dk geri çekilir
    final a = DateTime(2026, 12, 28, 21, 53, 0), b = DateTime(2026, 12, 28, 21, 53, 2);
    final f = fitRuns([(a, b)], 15 * 60 + 2);
    expect(f.single.$1, DateTime(2026, 12, 28, 21, 38, 0));
    expect(f.single.$2, b);
    // 21:00–22:00 ve 22:30–23:30 (120 dk), −40 dk → sondan kırpılır: 21:00–22:00, 22:30–22:50
    final r = [(t(28, 21, 0), t(28, 22, 0)), (t(28, 22, 30), t(28, 23, 30))];
    final g = fitRuns(r, 80 * 60);
    expect(g, [(t(28, 21, 0), t(28, 22, 0)), (t(28, 22, 30), t(28, 22, 50))]);
    // −70 dk → son aralık tamamen düşer, ilk aralıktan 10 dk kırpılır
    expect(fitRuns(r, 50 * 60), [(t(28, 21, 0), t(28, 21, 50))]);
    // fark yoksa aynen
    expect(fitRuns(r, 120 * 60), r);
    // aralık yoksa şimdi biten tek aralık
    final now = t(28, 22, 0);
    expect(fitRuns(const [], 30 * 60, now: now), [(t(28, 21, 30), now)]);
  });
}
