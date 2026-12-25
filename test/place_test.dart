import 'package:cakir/daily.dart';
import 'package:cakir/dictation.dart';
import 'package:cakir/models.dart';
import 'package:cakir/place.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  final now = DateTime(2026, 12, 24, 15);

  test('okulda ders sayısından süre, yer ve geometri etiketi', () {
    final s = makeTestState();
    final r = parseDictation('Bugün okulda 2 ders geometri çözdüm', s, now: now);
    expect(r.entries.length, 1);
    final e = r.entries.first;
    expect(e.place, 'okul');
    expect(e.lessons, 2);
    expect(e.minutes, 80);
    expect(e.minutesEstimated, isTrue);
    expect(e.note, 'Geometri');
    applyDictation(s, r, at: now);
    final l = s.logs.last;
    expect(l.place, 'okul');
    expect(isGeometryLog(s, l), isTrue);
    // ders süresi ayarı
    s.updateSettings((x) => x.lessonMin = 30);
    expect(parseDictation('okulda 3 ders fizik çalıştım', s, now: now).entries.first.minutes, 90);
  });

  test('birden çok yer ve ders: okul, ev, dershane, kurs, kütüphane', () {
    final s = makeTestState();
    final r = parseDictation('okulda iki ders geometri, bir ders paragraf çözdüm. akşam evde 1 saat fizik çalıştım', s, now: now);
    expect([for (final e in r.entries) e.place], ['okul', 'okul', 'ev']);
    expect([for (final e in r.entries) e.minutes], [80, 40, 60]);
    expect(r.entries[1].note, 'Paragraf');

    final d = parseDictation('dershanede 3 test kimya çözdüm', s, now: now).entries.single;
    expect(d.place, 'dershane');
    expect(d.questions, 3 * questionsPerTest);
    expect(d.questionsEstimated, isTrue);

    final k = parseDictation('kursta türevden 25 soru çözdüm 20 doğru 5 yanlış', s, now: now).entries.single;
    expect((k.place, k.questions, k.correct, k.wrong, k.minutes), ('kurs', 25, 20, 5, 0));

    final b = parseDictation('boş derste noktalama çözdüm, sonra kütüphanede 1 saat organik kimya', s, now: now).entries;
    expect([for (final e in b) e.place], ['okul', 'kutuphane']);
    expect(s.curriculum.topicById[b.first.topicId]!.name, contains('Noktalama'));
  });

  test('okul dersinin adı çalışılan ders sayılmaz; "ve 1 ders" ayrı kayıt', () {
    final s = makeTestState();
    final e = parseDictation('din dersinde 40 paragraf sorusu çözdüm', s, now: now).entries.single;
    expect((e.place, e.subjectId, e.questions, e.minutes), ('okul', 'tyt-tur', 40, 40));
    final two = parseDictation('okulda 2 ders trigonometri ve 1 ders problem çözdüm', s, now: now).entries;
    expect(two.length, 2);
    expect([for (final x in two) x.minutes], [80, 40]);
    final t = parseDictation('teneffüste 10 soru mitoz çözdüm', s, now: now).entries.single;
    expect((t.place, t.minutes, t.questions), ('okul', 10, 10));
  });

  test('yer yardımcıları ve kayıt JSON', () {
    expect(placeIn('okuldan sonra evde calistim'), 'ev');
    expect(placeIn('bugun okulda 2 ders'), 'okul');
    expect(placeIn('etutte 20 soru'), 'kurs');
    expect(placeIn('trigonometri calistim'), isNull);
    expect(guessPlace(DateTime(2026, 12, 24, 10)), 'okul'); // perşembe
    expect(guessPlace(DateTime(2026, 12, 26, 10)), 'ev'); // cumartesi
    final l = StudyLog(id: 'x', date: now, minutes: 40, place: 'okul');
    expect(StudyLog.fromJson(l.toJson()).place, 'okul');
    expect(StudyLog.fromJson(StudyLog(id: 'y', date: now).toJson()).place, '');
  });
}
