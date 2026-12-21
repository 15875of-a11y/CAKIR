import 'dart:math' as math;

import 'models.dart';
import 'pace.dart';
import 'routine.dart';
import 'state.dart';
import 'util.dart';

/// Karma (interleaved) çalışma planı üretir.
///
/// Kurallar:
///  * Dersler ağırlıklı sırayla dönüşümlü gelir; aynı gün aynı ders iki kez
///    çıkmaz. Böylece bir gün üslü sayılar, ertesi gün fizik, sonraki gün
///    köklü sayılar gibi karışık bir akış oluşur.
///  * Her ders kendi içinde konu sırasını izler (üslü → köklü → …).
///  * Bir dersten [Settings.mixEvery] yeni konu çalışıldıktan sonra o dersin
///    sıradaki gününde son konuları karıştıran bir "Karma Çalışma" gelir.
///  * Biten konular 1-3-7-21-45 gün aralıklarla "Tekrar" olarak döner.
///  * Haftanın deneme gününde deneme + analiz planlanır.
class Planner {
  Planner(this.state);
  final AppState state;

  static const _weights = {
    'tyt-mat': 5,
    'tyt-tur': 4,
    'ayt-mat': 4,
    'tyt-fiz': 2,
    'tyt-kim': 2,
    'tyt-biy': 2,
    'ayt-fiz': 3,
    'ayt-kim': 3,
    'ayt-biy': 3,
    'ayt-edb': 4,
    'ayt-tar': 3,
    'ayt-cog': 3,
    'ayt-fel': 2,
  };

  List<PlanTask> build(DateTime from, int days) {
    final s = state.settings;
    final out = <PlanTask>[];

    // Planlanabilir dersler ve sıradaki konuları.
    final subjects = <Subject>[];
    for (final e in state.curriculum.exams) {
      if (e.id != 'tyt' && s.field == 'DİL') continue;
      subjects.addAll(state.visibleSubjects(e));
    }
    final alreadyPlanned = <String>{
      for (final t in state.tasks)
        if (!t.date.isBefore(from) || t.done)
          if (t.kind == TaskKind.study) ...t.topicIds,
    };
    final queues = <String, List<Topic>>{
      for (final sub in subjects)
        sub.id: [
          for (final t in sub.topics)
            if (state.statusOf(t.id) != TopicStatus.done &&
                (state.progress[t.id]?.level ?? 0) < 3 && // iyi bildiğin konuyu baştan planlama
                !alreadyPlanned.contains(t.id))
              t,
        ],
    };
    subjects.removeWhere((sub) => queues[sub.id]!.isEmpty);

    // Karma test sayaçları: son çalışılan konular.
    final recent = <String, List<Topic>>{for (final sub in subjects) sub.id: []};

    // Ağırlıklı round-robin (smooth weighted).
    final current = <String, int>{for (final sub in subjects) sub.id: 0};
    int weightOf(Subject sub) => _weights[sub.id] ?? 2;
    final totalWeight = subjects.fold<int>(0, (a, sub) => a + weightOf(sub));
    Subject? nextSubject(Set<String> usedToday) {
      Subject? best;
      for (final sub in subjects) {
        current[sub.id] = current[sub.id]! + weightOf(sub);
      }
      for (final sub in subjects) {
        if (usedToday.contains(sub.id)) continue;
        if (queues[sub.id]!.isEmpty && recent[sub.id]!.isEmpty) continue;
        if (best == null || current[sub.id]! > current[best.id]!) best = sub;
      }
      if (best != null) current[best.id] = current[best.id]! - totalWeight;
      return best;
    }

    final pace = paceFactor(state);
    var weekIndex = 0;
    for (var i = 0; i < days; i++) {
      final day = addDays(from, i);
      // Haftalık programdaki kütüphane/ev blokları; ödevlerin günlük payı düşülür.
      // Kişisel hız: görevler genelde planın %20 fazlası sürüyorsa güne %20 az iş koy.
      // Günlük saat hedefinden (optimum) fazlası planlanmaz.
      final room = math.min(studyBudgetOn(state, day), s.dailyMinutes);
      var budget = ((room - homeworkMinutesOn(state, day)) / pace).round();
      final existing = state.tasks.where((t) => sameDay(t.date, day)).toList();
      budget -= existing.fold<int>(0, (a, t) => a + t.minutes);

      // 1) Deneme günü
      if (day.weekday == s.examWeekday) {
        final ayt = s.field != 'DİL' && weekIndex.isOdd;
        weekIndex++;
        if (!existing.any((t) => t.kind == TaskKind.exam)) {
          out.add(PlanTask(
            id: newId(),
            date: day,
            kind: TaskKind.exam,
            title: ayt ? 'AYT Denemesi' : 'TYT Denemesi',
            subtitle: ayt
                ? 'Süre tut, gerçek sınav gibi çöz • netlerini Denemeler\'e gir'
                : '120 soru • 165 dk • netlerini Denemeler\'e gir',
            minutes: ayt ? 180 : 165,
            questions: ayt ? 80 : 120,
          ));
          out.add(PlanTask(
            id: newId(),
            date: day,
            kind: TaskKind.custom,
            title: 'Deneme Analizi',
            subtitle: 'Yanlış ve boşları tek tek incele, eksik konuları not et',
            minutes: 45,
          ));
          budget -= (ayt ? 180 : 165) + 45;
        }
      }

      // 2) Günü gelen tekrarlar (en fazla 3)
      final reviews = state
          .dueReviews(day)
          .where((t) => !existing.any((x) => x.topicIds.contains(t.id)))
          .where((t) => !out.any((x) => x.kind == TaskKind.review && x.topicIds.contains(t.id)))
          .take(3);
      for (final t in reviews) {
        final stage = state.progressOf(t.id).reviewStage;
        out.add(PlanTask(
          id: newId(),
          date: day,
          kind: TaskKind.review,
          title: t.name,
          subtitle: '${stage + 1}. tekrar • özet + karışık soru',
          subjectId: t.subject.id,
          topicIds: [t.id],
          minutes: 20,
          questions: 15,
        ));
        budget -= 20;
      }

      // 3) Yeni konu / karma blokları
      final usedToday = <String>{
        for (final t in existing)
          if (t.subjectId != null) t.subjectId!,
      };
      var guard = 0;
      while (budget >= 30 && guard++ < 20) {
        final sub = nextSubject(usedToday);
        if (sub == null) break;
        usedToday.add(sub.id);
        final rec = recent[sub.id]!;

        if (rec.length >= s.mixEvery || (queues[sub.id]!.isEmpty && rec.isNotEmpty)) {
          final mins = 40;
          out.add(PlanTask(
            id: newId(),
            date: day,
            kind: TaskKind.mixed,
            title: '${sub.fullName} Karma Çalışma',
            subtitle: rec.map((t) => t.name).join(' + '),
            subjectId: sub.id,
            topicIds: [for (final t in rec) t.id],
            minutes: mins,
            questions: 30,
          ));
          rec.clear();
          budget -= mins;
          continue;
        }

        final topic = queues[sub.id]!.removeAt(0);
        final mins = state.targetMinutes(topic);
        out.add(PlanTask(
          id: newId(),
          date: day,
          kind: TaskKind.study,
          title: topic.name,
          subtitle: '${sub.fullName} • ${topic.code}',
          subjectId: sub.id,
          topicIds: [topic.id],
          minutes: mins,
          questions: state.targetQuestions(topic),
        ));
        rec.add(topic);
        budget -= mins;
      }
    }
    return out;
  }
}
