import 'package:cakir/models.dart';
import 'package:cakir/projections.dart';
import 'package:cakir/state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  late AppState s;
  setUp(() => s = makeTestState());

  test('son N soru doğru oranı, en yeniden geriye', () {
    final t = s.curriculum.topicById.values.first;
    final now = DateTime.now();
    s.addLog(StudyLog(id: 'a', date: now.subtract(const Duration(days: 2)), topicId: t.id, questions: 40, correct: 20, wrong: 20));
    s.addLog(StudyLog(id: 'b', date: now.subtract(const Duration(days: 1)), topicId: t.id, questions: 20, correct: 18, wrong: 2));
    final a10 = recentAccuracy(s, t.id, 10);
    expect(a10.questions, 10);
    expect(a10.acc, closeTo(.9, 1e-9));
    final a40 = recentAccuracy(s, t.id, 40);
    expect(a40.acc, closeTo((18 + 10) / 40, 1e-9));
    expect(a40.sessions, [.5, .9]);
    expect(accVerdict(.9).$1, 'Çok iyi');
    expect(accVerdict(.4).$2, 0);
  });

  test('günde en fazla 2 ders: TYT ve AYT aynı ders, yıldızlar sırayla', () {
    final sub = s.curriculum.subjectById;
    final now = DateTime.now();
    s.addLog(StudyLog(id: '1', date: now, subjectId: 'tyt-mat', minutes: 30));
    s.addLog(StudyLog(id: '2', date: now, subjectId: 'ayt-mat', minutes: 30));
    s.addLog(StudyLog(id: '3', date: now, subjectId: 'ayt-fiz', minutes: 30));
    expect(sub.containsKey('ayt-fiz'), isTrue);
    expect(subjectsOn(s, now).length, 2);
    final r = weekStars(s);
    expect(r.levels.length, 6);
    expect(r.stars, 0);
    expect(r.next!.star, 1);
  });

  test('ayar: günde en fazla ders kaydedilir', () {
    s.updateSettings((x) => x.maxSubjects = 1);
    final j = s.settings.toJson();
    expect(j['ms'], 1);
    expect(Settings.fromJson(j).maxSubjects, 1);
  });
}
