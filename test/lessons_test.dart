import 'dart:convert';

import 'package:cakir/lessons.dart';
import 'package:cakir/models.dart';
import 'package:cakir/sync_merge.dart';
import 'package:cakir/util.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

const gemini = '''Tarih: 28.12.2026
Yer: Okul
- Matematik | 2 ders | Trigonometri, toplam-fark formülleri | verimli | 15 soru | 
- **Fizik** | 1 ders | Çembersel hareket | idare eder | 0 soru |
- İngilizce | 2 ders | Reading | boşa geçti | 0 soru | öğretmen yoktu
- Kimya | 50 dk | Tepkime hızı | | |

Tarih: 28.12.2026
Yer: Dershane
- Biyoloji | 2 ders | Sinir sistemi | | |''';

void main() {
  test('Gemini çıktısı okunur', () {
    final s = makeTestState();
    final days = parseLessonsText(gemini, s, day: DateTime(2026, 12, 27));
    expect(days.length, 2);
    final okul = days.first;
    expect(okul.day, DateTime(2026, 12, 28));
    expect(okul.place, 'okul');
    expect(okul.lessons.length, 4);
    final mat = okul.lessons[0];
    expect(mat.subjectKey, 'mat');
    expect(mat.count, 2);
    expect(mat.minutes, 2 * s.settings.lessonMin);
    expect(mat.rating, 3);
    expect(mat.questions, 15);
    expect(mat.topicId, isNotNull);
    expect(okul.lessons[1].subject, 'Fizik');
    expect(okul.lessons[1].rating, 2);
    final ing = okul.lessons[2];
    expect(ing.subjectKey, isNull);
    expect(ing.rating, 1);
    expect(ing.note, 'öğretmen yoktu');
    expect(okul.lessons[3].minutes, 50);
    expect(days[1].place, 'dershane');
    expect(days[1].lessons.single.subjectKey, 'biy');
  });

  test('aynı gün yeniden yapıştırınca çift olmaz; özet ve eşitleme', () {
    final s = makeTestState();
    for (var i = 0; i < 2; i++) {
      for (final d in parseLessonsText(gemini, s, day: today())) {
        s.saveLessonDay(d.day, d.place, d.lessons);
      }
    }
    expect(s.lessons.length, 5);
    s.addLog(StudyLog(id: newId(), date: DateTime(2026, 12, 28), subjectId: 'ayt-mat', minutes: 30));
    final h = hoursBetween(s, DateTime(2026, 12, 28), DateTime(2026, 12, 28));
    final mat = h.firstWhere((x) => x.key == 'mat');
    expect(mat.classMin, 2 * s.settings.lessonMin);
    expect(mat.selfMin, 30);
    expect(mat.goodMin, mat.classMin);
    final b = makeTestState();
    b.importBackup(jsonEncode(mergeBackups(s.backupJson(), b.backupJson())));
    expect(b.lessons.length, 5);
  });
}
