import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cakir/lifetime.dart';
import 'package:cakir/models.dart';
import 'package:cakir/report_pdf.dart';
import 'package:cakir/state.dart';
import 'package:cakir/util.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  test('bugüne kadarki analiz: toplamlar, seri, cumartesi haftaları, dersler, saatler, yorumlar', () {
    final s = makeTestState();
    final newton = s.curriculum.topicById['ayt-fiz-11-newton-hareket-yasalari']!;
    // Çar 23 Ara – Sal 29 Ara 2026; 26 Ara (Cmt) boş.
    s.addLog(StudyLog(id: 'a', date: DateTime(2026, 12, 23, 18, 0), subjectId: 'tyt-mat', minutes: 60, questions: 40, correct: 30, wrong: 6, kind: 'kitap', place: 'ev', mood: 3));
    s.addLog(StudyLog(id: 'b', date: DateTime(2026, 12, 24, 21, 0), subjectId: 'ayt-fiz', topicId: newton.id, minutes: 90, questions: 20, correct: 8, wrong: 10, kind: 'vsoru', place: 'kutuphane', mood: 1));
    s.addLog(StudyLog(id: 'c', date: DateTime(2026, 12, 25, 10, 0), subjectId: 'tyt-tur', minutes: 30, questions: 25, kind: 'kitap', place: 'okul'));
    // Gece yarısını geçen: 27 Ara 00:30'da biten 60 dk → 26 Ara 23:30'da başlamış (27'ye yazılı).
    s.addLog(StudyLog(id: 'd', date: DateTime(2026, 12, 27, 0, 30), subjectId: 'ayt-fiz', topicId: newton.id, minutes: 60, kind: 'video', place: 'ev'));
    // Birlikte kaydedilen iki bölüm (28 Ara 20:00): 19:00–19:30 ve 19:30–20:00.
    s.addLog(StudyLog(id: 'e1', date: DateTime(2026, 12, 28, 20, 0), subjectId: 'tyt-mat', minutes: 30, questions: 10, correct: 7, wrong: 3));
    s.addLog(StudyLog(id: 'e2', date: DateTime(2026, 12, 28, 20, 0, 0, 1), subjectId: 'tyt-mat', minutes: 30, questions: 15, correct: 12, wrong: 2));
    s.addLog(StudyLog(id: 'f', date: DateTime(2026, 12, 29, 9, 0), subjectId: 'tyt-mat', minutes: 45, questions: 30, correct: 20, wrong: 5));
    s.saveMockExam(MockExam(id: 'm1', date: DateTime(2026, 12, 5), kind: 'TYT', name: 'D1', scores: {'tur': const Score(26, 11), 'mat': const Score(12, 5)}));
    s.saveMockExam(MockExam(id: 'm2', date: DateTime(2026, 12, 20), kind: 'TYT', name: 'D2', scores: {'tur': const Score(30, 6), 'mat': const Score(15, 4)}));

    final r = buildLifetime(s, now: DateTime(2026, 12, 29, 22));
    expect(r.isEmpty, isFalse);
    expect(r.first, DateTime(2026, 12, 23));
    expect(r.spanDays, 7);
    expect(r.activeDays, 6); // 26 boş
    expect(r.currentStreak, 3); // 27, 28, 29
    expect(r.longestStreak, 3);
    expect(r.total.minutes, 345);
    expect(r.total.questions, 140);
    // Doğruluk yalnız D/Y girilenlerden: 40+20+10+15+30 = 115 soru, 77 doğru.
    expect(r.total.gq, 115);
    expect(r.total.gc, 77);
    expect(r.total.ungraded, 25);
    expect(r.bestDay, DateTime(2026, 12, 24));
    // Haftalar cumartesiden: 19 Ara ve 26 Ara haftaları.
    expect([for (final w in r.weeks) w.start], [DateTime(2026, 12, 19), DateTime(2026, 12, 26)]);
    expect(r.weeks.last.a.minutes, 165); // 27: 60, 28: 60, 29: 45
    expect(r.weeks.first.activeDays, 3);
    expect(r.pastWeeks, 1);
    // Dersler süreye göre: TYT Matematik 165, AYT Fizik 150, TYT Türkçe 30.
    expect(r.subjects.first.name, 'TYT Matematik');
    expect(r.subjects.first.a.minutes, 165);
    expect(r.subjects[1].a.minutes, 150);
    expect(r.topics.single.id, newton.id);
    expect(r.topics.single.a.minutes, 150);
    // Saat dağılımı tüm süreyi kapsar; gece yarısını geçen kayıt 23:00 ve 00:00 saatlerine bölünür.
    expect(r.hourMinutes.fold<int>(0, (a, b) => a + b), 345);
    expect(r.hourMinutes[23], 30);
    expect(r.hourMinutes[0], 30);
    expect(r.hourMinutes[19], 90); // iki bölüm 19:00–20:00 + Fizik 19:30–21:00'ın yarım saati
    expect(r.hourMinutes[20], 60);
    expect(r.byKind['kitap']!.minutes, 90);
    expect(r.byPlace['ev']!.minutes, 120);
    expect(r.exams.length, 2);
    // Yorumlar: süreklilik, gidişat yok (kısa geçmiş), sorular, dersler, denemeler.
    final titles = [for (final n in r.notes) n.title];
    expect(titles, containsAll(['Süreklilik', 'Sorular', 'Dersler', 'TYT denemeleri']));
    expect(r.notes.firstWhere((n) => n.title == 'Sorular').text, contains('25 sorunun doğru/yanlışı girilmemiş'));
    expect(r.notes.firstWhere((n) => n.title == 'TYT denemeleri').text, contains('ilk 34 net, son 42,5 net (+8,5)'));
    expect(r.tips, isNotEmpty);
  });

  test('bugüne kadarki analiz PDF: 3 aylık veriyle ve boş veriyle hazırlanır', () async {
    ByteData font(String w) => ByteData.sublistView(File('assets/fonts/Jakarta-$w.ttf').readAsBytesSync());
    final f = ReportFonts(font('400'), font('700'), font('800'));
    final now = DateTime(2026, 12, 29, 22);
    final s = makeTestState();
    fillDemo(s, dayOf(now), 95);
    final r = buildLifetime(s, now: now);
    expect(r.activeDays, greaterThan(60));
    expect(r.weeks.length, greaterThanOrEqualTo(14));
    expect(r.notes.length, greaterThanOrEqualTo(8));
    final bytes = await lifetimeReportPdf(s, f, now: now);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    final out = Platform.environment['LIFETIME_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
    final empty = await lifetimeReportPdf(makeTestState(), f, now: now);
    expect(String.fromCharCodes(empty.take(4)), '%PDF');
    expect(lifetimeFileName(now: now), 'Bugüne kadarki analiz 29.12.2026.pdf');
  });

  test('kayıt yokken analiz boş ve çökmez', () {
    final s = makeTestState();
    final r = buildLifetime(s);
    expect(r.isEmpty, isTrue);
    expect(r.notes.single.title, 'Henüz kayıt yok');
    expect(r.weeks, isEmpty);
  });
}

/// Deneme verisi: [days] gün geriye, rastgele ama tekrarlanabilir kayıtlar ve denemeler.
void fillDemo(AppState s, DateTime end, int days) {
  final rnd = math.Random(7);
  final subs = [for (final e in s.curriculum.exams) ...s.visibleSubjects(e)];
  const kinds = ['video', 'vsoru', 'kitap', ''];
  const places = ['ev', 'okul', 'dershane', 'kutuphane', ''];
  for (var i = days; i >= 0; i--) {
    final d = addDays(end, -i);
    if (rnd.nextDouble() < .14) continue;
    final n = 1 + rnd.nextInt(4);
    var at = DateTime(d.year, d.month, d.day, d.weekday >= 6 ? 10 : 16, rnd.nextInt(50));
    for (var j = 0; j < n; j++) {
      final sb = subs[(rnd.nextDouble() < .45 ? rnd.nextInt(3) : rnd.nextInt(subs.length))];
      final topics = sb.topics.toList();
      final tp = topics[rnd.nextInt(topics.length)];
      final m = 25 + rnd.nextInt(95);
      final kind = kinds[rnd.nextInt(4)];
      final q = kind == 'video' ? 0 : (rnd.nextDouble() < .75 ? 10 + rnd.nextInt(45) : 0);
      final graded = q > 0 && rnd.nextDouble() < .8;
      final c = graded ? (q * (.42 + rnd.nextDouble() * .48)).round() : 0;
      final w = graded ? ((q - c) * (.45 + rnd.nextDouble() * .45)).round() : 0;
      at = at.add(Duration(minutes: m + 10 + rnd.nextInt(40)));
      if (!sameDay(at, d)) break;
      s.addLog(StudyLog(
        id: 'g$i-$j',
        date: at,
        subjectId: sb.id,
        topicId: tp.id,
        minutes: m,
        questions: q,
        correct: c,
        wrong: w,
        kind: kind,
        place: places[rnd.nextInt(5)],
        mood: rnd.nextDouble() < .5 ? 1 + rnd.nextInt(5) : null,
        rating: rnd.nextDouble() < .4 ? 1 + rnd.nextInt(4) : null,
      ));
    }
  }
  for (var i = 0; i < 6; i++) {
    s.saveMockExam(MockExam(id: 't$i', date: addDays(end, -80 + i * 14), kind: 'TYT', name: 'TYT ${i + 1}', scores: {
      'tur': Score(22 + i, 12 - i), 'sos': Score(9 + i ~/ 2, 6), 'mat': Score(8 + i * 2, 8 - i), 'fen': Score(6 + i, 8),
    }));
  }
  for (var i = 0; i < 3; i++) {
    s.saveMockExam(MockExam(id: 'a$i', date: addDays(end, -50 + i * 21), kind: 'AYT', name: 'AYT ${i + 1}', scores: {
      'mat': Score(8 + i * 3, 7, 40), 'fiz': Score(3 + i, 4, 14), 'kim': Score(4, 3, 13), 'biy': Score(4 + i, 3, 13),
    }));
  }
}
