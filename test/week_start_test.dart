import 'package:cakir/models.dart';
import 'package:cakir/routine.dart';
import 'package:cakir/util.dart';
import 'package:cakir/week.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  test('haftalık soru sayacı cumartesiden başlar: cumartesi ve pazar aynı haftada', () {
    final s = makeTestState(); // hafta başı varsayılan cumartesi
    expect(s.settings.planDay, DateTime.saturday);
    final sat = DateTime(2026, 12, 26), sun = DateTime(2026, 12, 27), fri = DateTime(2026, 12, 25);
    s.addLog(StudyLog(id: 'a', date: DateTime(2026, 12, 26, 15), subjectId: 'tyt-mat', questions: 30));
    s.addLog(StudyLog(id: 'b', date: DateTime(2026, 12, 27, 15), subjectId: 'tyt-mat', questions: 40));
    s.addLog(StudyLog(id: 'c', date: DateTime(2026, 12, 25, 15), subjectId: 'tyt-mat', questions: 50));
    final w = weekQuestions(s, DateTime(2026, 12, 29));
    expect(w.start, sat);
    expect(w.total, 70);
    expect(w.perDay.take(2).toList(), [30, 40]);
    expect(w.dayShort(0), 'Cmt');
    expect(w.dayLong(1), 'Pazar');
    expect(w.indexOf(sun), 1);
    expect(w.indexOf(fri), -1);
    expect(weekQuestions(s, fri).total, 50);
    expect(weekQuestionsText(s, w), contains('Cumartesi: 30'));
    // Kalan gün: cumartesi başında 7, cuma günü 1.
    expect(w.daysLeft(sat), 7);
    expect(w.daysLeft(DateTime(2027, 1, 1)), 1);
  });

  test('haftalık plan: hafta cumartesi başlar, pazar günü aynı haftanın planı görünür', () {
    final s = makeTestState();
    expect(planWeekStart(s, DateTime(2026, 12, 27)), DateTime(2026, 12, 26));
    expect(planWeekStart(s, DateTime(2027, 1, 1)), DateTime(2026, 12, 26));
    expect(planWeekStart(s, DateTime(2027, 1, 2)), DateTime(2027, 1, 2));
    expect(weekStartOn(DateTime.monday, DateTime(2026, 12, 27)), DateTime(2026, 12, 21));
    expect(weekStartName(s), 'Cumartesi');
    final t0 = today();
    s.saveWeek(WeekPlan(start: planWeekStart(s, t0), dailyMinutes: 180, goals: []));
    expect(s.thisWeek, isNotNull);
    expect(s.thisWeek!.start.weekday, DateTime.saturday);
  });
}
