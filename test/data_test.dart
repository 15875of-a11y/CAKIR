import 'dart:typed_data';
import 'dart:math';
import 'dart:convert';
import 'dart:io';

import 'package:cakir/cloud/admin_data.dart';
import 'package:cakir/cloud/app_usage.dart';
import 'package:cakir/dictation.dart';
import 'package:cakir/screens/insights.dart' show weakTopics;
import 'package:cakir/exam_analysis.dart';
import 'package:cakir/goal.dart';
import 'package:cakir/week.dart';
import 'package:cakir/report_pdf.dart';
import 'package:cakir/roadmap.dart';
import 'package:cakir/rank_model.dart';
import 'package:cakir/rank_sim.dart';
import 'package:cakir/voice_fill.dart';
import 'package:cakir/daily.dart';
import 'package:cakir/sport.dart';
import 'package:cakir/screens/stopwatch.dart' show segmentMinutes;
import 'package:cakir/lock.dart';
import 'package:cakir/backlog.dart';
import 'package:cakir/models.dart';
import 'package:cakir/motivation.dart';
import 'package:cakir/oys.dart';
import 'package:cakir/pace.dart';
import 'package:cakir/plotter.dart';
import 'package:cakir/routine.dart';
import 'package:cakir/session.dart';
import 'package:cakir/util.dart';
import 'package:cakir/school.dart';
import 'package:cakir/state.dart';
import 'package:cakir/sync_merge.dart';
import 'package:flutter_test/flutter_test.dart';

AppState makeTestState() => _state();

AppState _state() {
  final s = AppState();
  s.curriculum = Curriculum.fromJson(jsonDecode(File('assets/curriculum.json').readAsStringSync()));
  YksData.instance ??= YksData.parse(File('assets/yks_data.json').readAsStringSync());
  return s;
}

void main() {
  test('zayıf konular: düşük seviye ve düşük başarı öne çıkar, iyi bilinen çıkmaz', () {
    final s = _state();
    final ts = s.curriculum.exams.first.subjects[1].topics.toList();
    s.setLevel(ts[0].id, 0);
    s.setLevel(ts[1].id, 4);
    s.addLog(StudyLog(id: 'w1', date: DateTime.now(), topicId: ts[2].id, questions: 20, correct: 8, wrong: 12));
    final w = weakTopics(s);
    expect(w.first.topic.id, ts[0].id);
    expect(w.any((x) => x.topic.id == ts[2].id), isTrue);
    expect(w.any((x) => x.topic.id == ts[1].id), isFalse);
  });

  test('seviye: bitmemiş konu da yüzdeyle sayılır, test seviyeyi verir, cihazlar arası birleşir', () {
    final s = _state();
    final sub = s.curriculum.exams.first.subjects[1];
    final t = sub.topics.first;
    expect(s.masteryOf(t), 0);
    s.setLevel(t.id, 3);
    expect(s.masteryOf(t), .75);
    expect(s.statusOf(t.id), TopicStatus.studying);
    expect(levelFromTest(9), 4);
    expect(levelFromTest(7), 3);
    expect(levelFromTest(5), 2);
    expect(levelFromTest(1), 0);
    final t2 = sub.topics.elementAt(1);
    if (t2.outcomes.isNotEmpty) {
      s.setKazanim(t2.id, t2.outcomes.first.code, 2);
      expect(s.masteryOf(t2), greaterThan(0));
    }
    final pr = s.subjectProgress(sub);
    expect(pr.measured, greaterThanOrEqualTo(1));
    expect(pr.mastery, greaterThan(0));
    final back = AppState()..curriculum = s.curriculum;
    back.importBackup(jsonEncode(s.backupJson()));
    expect(back.progress[t.id]!.level, 3);
    // birleştirme: daha yeni ölçülen seviye kazanır
    final a = jsonDecode(jsonEncode(s.backupJson())) as Map<String, dynamic>;
    final b = jsonDecode(jsonEncode(s.backupJson())) as Map<String, dynamic>;
    (b['progress'][t.id] as Map)['lv'] = 1;
    (b['progress'][t.id] as Map)['la'] = DateTime.now().add(const Duration(hours: 1)).toIso8601String();
    final m = mergeBackups(a, b);
    expect((m['progress'][t.id] as Map)['lv'], 1);
  });

  test('dikte: sayı kelimeleri, konu, doğru/yanlış, süre ve oturma-kalkma saatleri ayrıştırılır', () {
    final s = _state();
    expect(digitize('kirk bes soru'), '45 soru');
    expect(digitize('yuz yirmi uc'), '123');
    expect(digitize('ondan sonra'), 'ondan sonra');
    final r = parseDictation(
        'Bugün trigonometrik oranlardan yaklaşık otuz soru çözdüm, on sekiz doğru on iki yanlış çıktı, '
        'bir saat beş dakika sürdü. Ondan sonra limit hız konusunu bitirdim. '
        'Bir de fizikten 20 soru çözdüm.',
        s);
    expect(r.entries.length, 3);
    final a = r.entries[0];
    expect(s.curriculum.topicById[a.topicId]!.name, contains('Trigonometrik'));
    expect((a.questions, a.correct, a.wrong, a.minutes), (30, 18, 12, 65));
    final b = r.entries[1];
    expect(s.curriculum.topicById[b.topicId]!.name, 'Limit Hız');
    expect(b.finished, true);
    expect(r.entries[2].subjectId, endsWith('-fiz'));
    expect(r.entries[2].topicId, isNull);
    expect(r.entries[2].questions, 20);

    final r2 = parseDictation('Saat 3te oturdum 5te kalktım, paragraf çalıştım 40 soru', s);
    expect(r2.sessionMinutes, 120);
    expect(r2.entries.single.minutes, 120);
    expect(r2.entries.single.questions, 40);

    final before = s.logs.length;
    applyDictation(s, r);
    expect(s.logs.length, before + 2);
    expect(s.statusOf(b.topicId!), TopicStatus.done);
  });

  test('saat hedefi: sesle plan, günler, süre dağıtımı ve kayıtların seçimlere düşmesi', () {
    final s = _state();
    final now = DateTime(2026, 12, 15, 16); // Salı
    final t0 = dayOf(now);
    s.settings
      ..dailyMinutes = 240
      ..minMinutes = 120
      ..maxMinutes = 360;

    // Fiil cümle sonunda; gün sonraki cümleye taşınmaz; listede olmayan konu (türev) dersiyle tanınır.
    final r = parseDictation(
      'Bugün 1 saat türev, 30 dakika paragraf çalışacağım. Yarın 2 saat organik kimya yapacağım. '
      'Perşembe 1,5 saat tarih olsun. Haftaya pazartesi edebiyat. Dün 40 soru çözdüm.',
      s,
      now: now,
    );
    final plans = r.plans;
    expect(plans.map((e) => (daysBetween(t0, e.day!), e.subjectId, e.minutes)).toList(), [
      (0, 'ayt-mat', 60),
      (0, 'tyt-tur', 30),
      (1, 'ayt-kim', 120),
      (2, 'tyt-tar', 90),
      (6, 'ayt-edb', 120), // süre söylenmedi: o günün boş saatinden (en çok 2 sa)
    ]);
    expect(plans.first.note, 'Türev');
    expect(r.done.single.questions, 40);
    expect(daysBetween(t0, r.done.single.day!), -1);

    // Geçmiş anlatım plan sayılmaz; "Sesle planla"da fiilsiz cümle plandır.
    expect(parseDictation('Trigonometriden 30 soru çözdüm', s, now: now).plans, isEmpty);
    final pd = parseDictation('türev 1 saat, paragraf yarım saat', s, planDefault: true, now: now);
    expect(pd.plans.map((e) => e.minutes), [60, 30]);

    // Kaydedilen planlar güne yazılır, kayıtlar seçimlere dağılır.
    applyDictation(s, parseDictation('Bugün 1 saat türev, 30 dakika paragraf çalışacağım. Bir de 1 saat serbest çalışacağım', s));
    final today0 = today();
    final picks = s.picksOn(today0);
    expect(picks, hasLength(3));
    expect(picks.last.free, true);
    final mat = s.curriculum.subjectById['ayt-mat']!.topics.first;
    s.addLog(StudyLog(id: 'a', date: DateTime.now(), topicId: mat.id, minutes: 40, questions: 20)); // ders eşleşir
    s.addLog(StudyLog(id: 'b', date: DateTime.now(), subjectId: 'tyt-tur', minutes: 30, questions: 25)); // paragraf
    s.addLog(StudyLog(id: 'c', date: DateTime.now(), subjectId: 'tyt-biy', minutes: 25)); // serbest seçime düşer
    final st = s.pickStats(today0);
    expect(st.of(picks[0]).minutes, 40);
    expect(st.of(picks[1]).questions, 25);
    expect(s.pickDone(picks[1], st), true);
    expect(st.of(picks[2]).minutes, 25);
    expect(st.unplanned.minutes, 0);
    expect(st.studied, 95);
    expect(st.planned, 150);
    expect(gateOf(s).total, 3);
    expect(gateOf(s).done, 1);

    // Saat hedefi modunda otomatik görevler gizlenir, birikmez.
    s.tasks.add(PlanTask(id: 'auto1', date: addDays(today0, -2), kind: TaskKind.study, title: 'x', minutes: 40));
    expect(s.missedCount, 0);
    s.settings.planMode = 1;
    expect(s.missedCount, 1);
    s.settings.planMode = 0;

    // Seçimler yedeğe girer ve cihazlar arası birleşir.
    final a = jsonDecode(jsonEncode(s.backupJson())) as Map<String, dynamic>;
    final s2 = _state()..importBackup(jsonEncode(a));
    expect(s2.picksOn(today0), hasLength(3));
    final b = jsonDecode(jsonEncode(a)) as Map<String, dynamic>;
    (b['in'] as List).add(StudyPick(id: 'diger', date: addDays(today0, 1), subjectId: 'tyt-fiz', minutes: 45).toJson());
    final m = mergeBackups(a, b);
    expect((m['in'] as List).length, 4);
  });

  test('bugün yaptıkların: plan dışı kayıt bugüne yazılır, görev bitmeden ilerleme sayılır', () {
    final s = _state();
    final topic = s.curriculum.topicById.values.first;
    final t0 = today();
    final task = PlanTask(
        id: 'g1', date: t0, kind: TaskKind.study, title: topic.name, topicIds: [topic.id], minutes: 75, questions: 50);
    s.addTask(task);
    s.addLog(StudyLog(id: 'l1', date: DateTime.now(), topicId: topic.id, minutes: 65, questions: 30, correct: 18, wrong: 12));
    s.addLog(StudyLog(id: 'l2', date: DateTime.now(), minutes: 20, questions: 10));
    s.addLog(StudyLog(id: 'l3', date: addDays(t0, -1), topicId: topic.id, minutes: 40, questions: 20));
    expect(s.logsOn(t0).length, 2);
    expect(s.totalsBetween(t0, t0), (minutes: 85, questions: 40));
    expect(s.taskLogged(task), (minutes: 65, questions: 30));
  });

  test('eski sürüm yedeği (school / eksik konu alanı yok) yüklenir', () {
    final s = _state();
    s.importBackup(jsonEncode({
      'app': 'cakir',
      'version': 1,
      'settings': {'name': 'A', 'field': 'SAY', 'onboarded': true},
      'progress': {
        'tyt-mat-9-1-1': {'s': 2}
      },
      'logs': [],
      'tasks': [],
      'exams': [
        {
          'id': 'e1',
          'd': '2026-12-01T00:00:00.000',
          'k': 'TYT',
          'n': 'D1',
          's': {
            'tur': [30, 5]
          }
        }
      ],
    }));
    expect(s.mockExams, hasLength(1));
    expect(s.mockExams.first.missed, isEmpty);
    expect(s.school, isEmpty);
    // Eski konu kimliği yeni konu ağacına taşınır.
    expect(s.statusOf('tyt-mat-9-sayi-kumeleri-ve-islem-ozellikleri'), TopicStatus.done);
  });

  test('soru sayısı ve eksik konular kaydedilip geri okunur', () {
    final m = MockExam(
      id: 'x',
      date: DateTime(2026, 12, 6),
      kind: 'TYT',
      name: 'D',
      scores: {'sos': const Score(10, 4, 25), 'tur': const Score(30, 5)},
      missed: {'tyt-mat-9-1-1': 2},
    );
    final back = MockExam.fromJson(jsonDecode(jsonEncode(m.toJson())));
    expect(back.scores['sos']!.total, 25);
    expect(back.scores['tur']!.total, isNull);
    expect(back.countOf(tytSections[1]), 25);
    expect(back.missed['tyt-mat-9-1-1'], 2);
  });

  test('sonuç metni içe aktarılır', () {
    final s = _state();
    final m = parseExamText(s, '''#ÇAKIR-DENEME
ad: 345 TYT-3
sinav: TYT
tarih: 06.12.2026
Türkçe: 40 soru 28 D 7 Y
Sosyal Bilimler: 25 soru 11 D 4 Y
Temel Matematik: 18 D 9 Y
Fen Bilimleri: 20 soru 7 D 5 Y
eksik: tyt-mat-9-1-1 x2; tyt-tur-t-1-3; olmayan-konu''');
    expect(m.kind, 'TYT');
    expect(m.name, '345 TYT-3');
    expect(m.date, DateTime(2026, 12, 6));
    expect(m.scores['tur']!.correct, 28);
    expect(m.scores['sos']!.total, 25);
    expect(m.scores['mat']!.wrong, 9);
    expect(m.scores['fen']!.total, isNull);
    expect(m.missed, {'tyt-mat-9-sayi-kumeleri-ve-islem-ozellikleri': 2, 'tyt-tur-0-cumlede-anlam': 1});

    s.saveMockExam(m);
    final a = analyzeExam(s, m);
    expect(a.sections, hasLength(4));
    expect(a.total, 125);
    expect(a.gaps, hasLength(2));
    expect(a.totalHours, greaterThan(0));
  });

  test('okul notları: ortalama, ağırlıklı ortalama, gereken not', () {
    final s = _state();
    SchoolExam x(String c, double? score, {String kind = 'Yazılı', int no = 1}) => SchoolExam(
        id: '$c$kind$no', course: c, term: 1, kind: kind, no: no, date: DateTime(2026, 11, 1), score: score);
    s.saveSchoolExam(x('Matematik', 60));
    s.saveSchoolExam(x('Matematik', 80, kind: 'Performans'));
    s.saveSchoolExam(x('Matematik', null, no: 2));
    s.saveSchoolExam(x('Tarih', 90));
    final sums = termSummaries(s, 1);
    final mat = sums.firstWhere((c) => c.course.name == 'Matematik');
    expect(mat.average, 70);
    // 3 sınavda 85 ortalama için: 85*3 - 140 = 115 -> ulaşılamaz
    expect(mat.needed(85), 115);
    expect(mat.needed(50), 10);
    // Matematik 6 saat, Tarih 2 saat: (70*6 + 90*2) / 8 = 75
    expect(termAverage(s, 1), 75);
    // eski kayıt (sx alanı yok) yine yüklenir
    final back = _state()..importBackup(s.exportBackup());
    expect(back.schoolExams, hasLength(4));
  });

  test('okul notları metinden aktarılır', () {
    final s = _state();
    final list = parseSchoolText(s, '''#ÇAKIR-OKUL
dönem: 1
Matematik | Yazılı 1 | 05.11.2026 | 78 | ayt-mat-11-1-1; ayt-mat-11-1-2
Fizik | Yazılı 1 | 18.12.2026 | - | ayt-fiz-11-1-1
Edebiyat | Performans 2 | 20.11.2026 | 92,5''');
    expect(list, hasLength(3));
    expect(list[0].course, 'Matematik');
    expect(list[0].score, 78);
    expect(list[0].topicIds, ['ayt-mat-11-fonksiyonlarda-dort-islem', 'ayt-mat-11-ustel-fonksiyonlar-ve-nitel-ozellikleri']);
    expect(list[1].pending, isTrue);
    expect(list[1].date, DateTime(2026, 12, 18));
    expect(list[2].course, 'Türk Dili ve Edebiyatı');
    expect(list[2].kind, 'Performans');
    expect(list[2].no, 2);
    expect(list[2].score, 92.5);
  });

  test('haftalık program: çalışma süresi, ödev payı, akış ve soru sayacı', () {
    final s = _state();
    // Pazartesi: kütüphane 16:20–20:00 = 220 dk → molalarla ~183 dk.
    expect(studyMinutesOn(s, DateTime.monday), 183);
    // Çarşamba dershane günü: yalnız 90 dk kütüphane.
    expect(studyMinutesOn(s, DateTime.wednesday), 75);
    expect(weeklyStudyMinutes(s), greaterThan(20 * 60));

    final t0 = today();
    final hw = Homework(id: 'h', title: 'Limit testleri', due: addDays(t0, 2), questions: 60);
    s.homework.add(hw);
    // 90 dk, 3 güne bölünür.
    expect(homeworkShare(hw, t0), 30);
    expect(homeworkShare(hw, addDays(t0, 3)), 0);

    final flow = buildDayFlow(s, t0);
    final study = flow.items.where((i) => isStudyBlock(i.block.kind));
    if (study.isNotEmpty) {
      expect(study.first.tasks.first.homework, hw);
      expect(study.first.tasks.first.order, 1);
    }

    s.logQuestions(subjectId: 'tyt-mat', questions: 40, correct: 30, wrong: 6);
    s.completeHomework(hw, questions: 60);
    final w = weekQuestions(s);
    expect(w.total, 100);
    expect(w.bySubject['tyt-mat'], 40);
    expect(weekQuestionsText(s, w), contains('100 / 500'));

    // Kaydet / geri yükle: program ve ödev korunur.
    s.routine.removeWhere((b) => b.weekday == DateTime.saturday);
    final restored = _state()..importBackup(jsonEncode(s.toJson()));
    expect(restored.routine.length, s.routine.length);
    expect(restored.homework.single.done, isTrue);
    expect(restored.settings.weeklyQuestions, 500);
  });

  test('OYS raporu (Excel) okunur, e-Okul notu korunur, kazanımlar eklenir', () {
    final s = _state();
    final x = parseOysReport(s, File('test/fixtures/oys_ornek_15012027.xlsx').readAsBytesSync(),
        fileName: 'oys_ornek_15012027.xlsx');
    expect(x.course, 'Kimya');
    expect(x.term, 1);
    expect(x.no, 2);
    expect(x.score, 62);
    expect(x.date, DateTime(2027, 1, 15));
    expect(x.outcomes, hasLength(2));
    final hiz = x.outcomes.firstWhere((o) => o.name.startsWith('Tepkime Hızı'));
    expect(hiz.max, 80);
    expect(hiz.got, 42);
    expect(hiz.topicId, startsWith('ayt-kim-11-'));
    expect(hiz.topicId, contains('hiz'));

    // e-Okul notu (metinden) önce girildiyse OYS puanı onu ezmez.
    s.mergeSchoolExam(parseSchoolText(s, 'Seçmeli Kimya (4 saat) | Yazılı 2 | 10.01.2027 | 64').single);
    final m = s.mergeSchoolExam(x, keepScore: true);
    expect(s.schoolExams, hasLength(1));
    expect(m.score, 64);
    expect(m.outcomes, hasLength(2));
    expect(m.topicIds, contains(hiz.topicId));
    expect(courseOf(s, 'Kimya').hours, 4);
    expect(weakOutcomes(s).single.outcome.name, startsWith('Tepkime Hızı'));
  });

  test('devamsızlık, yıl sonu, kazanım satırları ve diploma tahmini', () {
    final s = _state();
    final list = parseSchoolText(s, '''#ÇAKIR-OKUL
dönem: 1
devamsızlık: özürlü 8; özürsüz 3,5
yılsonu: 9=70; 10=80
Matematik (6 saat) | Yazılı 1 | - | 90
> Dörtgenlerin Açı ve Alan Özellikleri | 50 | 40
Yabancı Dil | Yazılı 1 | - | 60''');
    for (final x in list) {
      s.mergeSchoolExam(x);
    }
    expect(s.absentExcused, 8);
    expect(s.absentUnexcused, 3.5);
    expect(s.yearAverages, {9: 70.0, 10: 80.0});
    expect(s.schoolExams.first.outcomes.single.topicId, 'ayt-mat-11-dortgenlerin-ozellikleri');
    // (90·6 + 60·4) / 10 = 78 → 11. sınıf 78, 12 varsayılan 78 → diploma 76,5.
    expect(termAverage(s, 1), closeTo(78, 1e-9));
    final d = diplomaEstimate(s)!;
    expect(d.diploma, closeTo(76.5, 1e-9));
    expect(d.yksPoints, closeTo(76.5 * 5 * 0.12, 1e-9));
    final restored = _state()..importBackup(jsonEncode(s.toJson()));
    expect(restored.absentUnexcused, 3.5);
    expect(restored.schoolExams.first.outcomes.single.got, 40);
  });

  test('plotter: performans 100 sayılır, metin Plotter Studio bağlantısına gömülür', () {
    final s = _state();
    for (final x in parseSchoolText(s, '''Felsefe | Yazılı 1 | - | 59
Felsefe | Yazılı 2 | 20.01.2027 | -
Felsefe | Performans 1 | 15.01.2027 | -''')) {
      s.mergeSchoolExam(x);
    }
    final c = termSummaries(s, 1).single;
    // 70 ortalama: düz hesapta iki sınavda 75,5; performans 100 olursa yazılıda 51 yeter.
    expect(c.needed(70), closeTo(75.5, 1e-9));
    expect(c.needed(70, perf100: true), closeTo(51, 1e-9));

    final uri = plotterUri(name: 'Felsefe Performans 1', text: 'Çevre ve felsefe: ğüşıöç', size: 6);
    expect(uri.toString(), startsWith(plotterStudioUrl));
    final payload = uri.fragment.substring('cakir='.length);
    final job = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(payload)))) as Map<String, dynamic>;
    expect(job['text'], 'Çevre ve felsefe: ğüşıöç');
    expect(job['name'], 'Felsefe Performans 1');
    expect(plotterPages('a' * 2300), 3);
  });

  test('çalışma oturumu: adımlar süreye sığar, mola eklenir, ders tipine göre değişir', () {
    final s = _state();
    PlanTask task(String sub, String topic, int m, int q) =>
        PlanTask(id: 'x', date: today(), kind: TaskKind.study, title: 't', subjectId: sub, topicIds: [topic], minutes: m, questions: q);

    final mat = buildSession(s, task('tyt-mat', 'tyt-mat-0-temel-kavramlar-ve-sayi-basamaklari', 75, 50));
    final work = mat.steps.where((x) => x.kind != StepKind.rest).fold(0, (a, x) => a + x.minutes);
    expect(work, 75);
    expect(mat.steps.any((x) => x.kind == StepKind.examples), isTrue);
    expect(mat.steps.any((x) => x.kind == StepKind.rest), isTrue);
    expect(mat.steps.where((x) => x.kind == StepKind.test).single.title, '50 soru test');
    expect(mat.faq.map((f) => f.q), contains('Video izlerken not alayım mı?'));

    final tur = buildSession(s, task('tyt-tur', 'tyt-tur-0-sozcukte-anlam', 50, 40));
    expect(tur.steps.any((x) => x.kind == StepKind.examples), isFalse);
    expect(tur.steps.firstWhere((x) => x.kind == StepKind.learn).title, 'Kısa konu anlatımı');
    // Türkçede zamanın çoğu soruya gider.
    final t = tur.steps.firstWhere((x) => x.kind == StepKind.test).minutes;
    expect(t, greaterThan(tur.steps.firstWhere((x) => x.kind == StepKind.learn).minutes));

    // Okulda işlenen konu: video yerine okul notu.
    s.setSchoolTopic('ayt-mat', 'ayt-mat-11-fonksiyonlarin-bileskesi');
    final okul = buildSession(s, task('ayt-mat', 'ayt-mat-11-fonksiyonlarin-bileskesi', 90, 50));
    expect(okul.steps.firstWhere((x) => x.kind == StepKind.learn).title, startsWith('Okulda işlendi'));
  });

  test('süre takibi: kronometre kaydedilir, kişisel hız planı gerçekçi yapar', () {
    final s = _state();
    expect(paceFactor(s), 1);
    final d = addDays(today(), -1);
    for (var i = 0; i < 4; i++) {
      final t = PlanTask(id: 'p$i', date: d, kind: TaskKind.study, title: 't', minutes: 50, done: true);
      t.stepSec = [30 * 60, 30 * 60]; // 60 dk sürdü
      s.tasks.add(t);
    }
    expect(paceFactor(s), closeTo(1.2, 0.001));

    final t = PlanTask(id: 'r', date: today(), kind: TaskKind.study, title: 't', minutes: 40);
    expect(realisticMinutes(t, 1.2), 48);
    t.stepSec = [120, 0];
    t.stepIndex = 1;
    t.solved = 12;
    t.runStart = DateTime.now().subtract(const Duration(seconds: 60));
    final back = PlanTask.fromJson(jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>);
    expect(back.stepSec, [120, 0]);
    expect(back.stepIndex, 1);
    expect(back.solved, 12);
    expect(back.running, isTrue);
    expect(back.spentSec, inInclusiveRange(180, 182));
    expect(stepRange(40).fast, 30);
  });

  test('admin: oturum süreleri günlere bölünür, özet ve komut ilerlemesi doğru', () {
    final d = DateTime(2026, 12, 9); // Çarşamba
    final now = d.add(const Duration(hours: 20));
    final s1 = CloudSession(id: 1, userId: 'a', startedAt: d.subtract(const Duration(minutes: 30)), lastPing: d.add(const Duration(minutes: 45)));
    final s2 = CloudSession(id: 2, userId: 'a', startedAt: d.add(const Duration(hours: 17)), lastPing: d.add(const Duration(hours: 17, seconds: 10)));
    expect(appSecondsOn([s1], d), 45 * 60);
    expect(appSecondsOn([s1], addDays(d, -1)), 30 * 60);
    expect(s2.seconds, 60); // en az 1 dk
    expect(dailyAppMinutes([s1, s2], now, days: 2), [30, 46]);

    final a = CloudProfile(id: 'a', name: 'Ali', lastSeen: now.subtract(const Duration(seconds: 40)), stats: {'wq': 120, 'wt': 500, 'wm': 300}, statsAt: now);
    final b = CloudProfile(id: 'b', email: 'zey@x.com', lastSeen: now.subtract(const Duration(days: 3)));
    final adm = CloudProfile(id: 'z', name: 'Admin', role: 'admin');
    final snap = AdminSnapshot(
      now: now,
      profiles: [a, b, adm],
      sessions: [s1, s2],
      activity: [CloudActivity(id: 1, userId: 'b', at: now.subtract(const Duration(hours: 1)), kind: 'questions', questions: 30)],
      commands: [
        CloudCommand(id: 1, kind: 'task', title: 'x'),
        CloudCommand(id: 2, kind: 'message', title: 'y', target: 'a'),
      ],
      receipts: [CloudReceipt(commandId: 1, userId: 'a', status: 'done'), CloudReceipt(commandId: 1, userId: 'b')],
    );
    final sa = summarize(snap, a);
    expect(sa.online, isTrue);
    expect(sa.todayMin, 46);
    expect(sa.loginsToday, 1); // s1 dün başladı
    expect(sa.weekQuestions, 120);
    expect(sa.behindOn(now), isFalse); // Çarşamba: 2 gün geçti, sınır 500×2/7×0,8 ≈ 114
    final sb = summarize(snap, b);
    expect(sb.online, isFalse);
    expect(sb.weekQuestions, 30);
    expect(sb.inactive(now), isTrue);
    expect(sb.openCommands, 1);
    expect(b.displayName, 'zey');
    expect(snap.progressOf(snap.commands[0]), (targets: 2, seen: 2, done: 1));
    expect(snap.progressOf(snap.commands[1]).targets, 1);
    expect(snap.nameOf(null), 'Herkes');
    expect(snap.commands[0].toInsert()['target'], isNull);
    expect(CloudCommand(kind: 'homework', due: DateTime(2026, 1, 5)).toInsert()['due'], '2026-01-05');

    final st = buildStats(_state());
    expect(st['wt'], 500);
    expect(st.containsKey('wq'), isTrue);
  });

  test('otomatik takip: açılış/kapanış aralıkları', () {
    final d = DateTime(2026, 12, 11);
    AppEvent o(int h, int m) => AppEvent(app: 'Notes+', open: true, at: d.add(Duration(hours: h, minutes: m)));
    AppEvent c(int h, int m) => AppEvent(app: 'Notes+', open: false, at: d.add(Duration(hours: h, minutes: m)));
    final now = d.add(const Duration(hours: 23));
    final spans = buildSpans([
      o(20, 0), c(20, 40), // 40 dk
      o(20, 41), c(21, 0), // 1 dk kesinti → birleşir
      c(21, 5), // yetim kapanış → yok sayılır
      o(21, 30), o(21, 35), c(22, 0), // çift açılış → ilki geçerli
      o(22, 10), c(22, 10), // 0 sn → atılır
    ], now);
    expect(spans.length, 2);
    expect(spans[0].minutes, 60);
    expect(spans[1].minutes, 30);
    final day = usageOn(spans, d);
    expect(day.minutes, 90);
    expect(day.breaks, [30]);
    expect(fmtClockHm(day.first!), '20:00');
    // Kapanışı gelmeyen açılış 4 saatte kesilir; yakın zamandaysa "şu an" sayılır.
    final long = buildSpans([o(10, 0)], now);
    expect(long.single.capped, isTrue);
    expect(long.single.minutes, 240);
    final live = buildSpans([o(22, 30)], now);
    expect(live.single.live, isTrue);
    expect(live.single.minutes, 30);
    expect(dailyUsageMinutes(spans, now).last, 90);
  });

  test('konu ağacı: kazanımlar yüklenir, 11. sınıf sırası resmî programla aynı', () {
    final s = _state();
    final mat = s.curriculum.subjectById['ayt-mat']!;
    expect(mat.units.first.name, 'İstatistiksel Araştırma Süreci');
    expect(mat.units[1].topics.first.name, 'Dörtgenlerin Özellikleri');
    final fiz = s.curriculum.subjectById['ayt-fiz']!.units.first.topics.first;
    expect(fiz.name, 'Serbest Düşme');
    expect(fiz.outcomes.first.code, 'FİZ.11.1.1');
    expect(s.curriculum.resolveTopicId('ayt-kim-11-1-1'), 'ayt-kim-11-tepkimelerde-enerji-degisimi');
    final json = Curriculum.fromJson(jsonDecode(jsonEncode(s.curriculum.toJson())));
    expect(json.subjectById['ayt-fiz']!.units.first.hours, 54);
    expect(json.topicById[fiz.id]!.outcomes, hasLength(2));
  });

  test('motivasyon: 3000 cümle art arda, hiçbiri tekrar etmez', () {
    final s = _state()..settings.name = 'Deniz Kaya';
    final m = Motivator(s, Random(7));
    final seen = <String>{};
    for (var i = 0; i < 3000; i++) {
      expect(seen.add(m.next()), isTrue);
    }
    expect(seen.where((x) => x.contains('Deniz')), isNotEmpty);
  });

  test('biriken görevler günlere bölünür', () {
    final s = _state();
    s.settings.planMode = 1; // otomatik plan modu
    final t0 = today();
    for (var i = 0; i < 6; i++) {
      s.tasks.add(PlanTask(id: 'm$i', date: addDays(t0, -1 - i), kind: TaskKind.study, title: 'g$i', subjectId: 'ayt-mat', minutes: 40));
    }
    final b = backlogOf(s);
    expect(b.missed, hasLength(6));
    expect(b.missedMinutes, 240);
    expect(b.suggestedDays(), 4);
    final plan = splitPlan(s, b.missed, 3);
    expect(plan.map((d) => d.$2.length), [2, 2, 2]);
    expect(s.applySplit(plan), 6);
    expect(s.missedCount, 0);
  });

  test('hedef: sıralama küçüldükçe net artar, bölüm netleri toplamı tutar, plan kurulur', () {
    _state();
    for (final type in ['SAY', 'EA', 'SÖZ', 'DİL']) {
      double prev = 999;
      for (final r in [3000, 20000, 100000, 500000]) {
        final n = netsForRank(type, r);
        expect(n.tyt + n.ayt, lessThan(prev));
        prev = n.tyt + n.ayt;
        final tyt = n.sections.where((x) => x.exam == 'TYT').fold(0.0, (a, x) => a + x.net);
        expect((tyt - n.tyt).abs(), lessThan(2.1));
        for (final x in n.sections) {
          expect(x.net, inInclusiveRange(0, x.count));
        }
      }
    }
    final s = _state();
    final g = Goal(program: 'Uçak Mühendisliği', type: 'SAY', rank: 1000);
    s.updateSettings((x) => x.goal = g);
    final plan = buildGoalPlan(s, g);
    expect(plan.tier.maxRank, 1000);
    expect(plan.nets.tyt, greaterThan(100));
    expect(plan.subjects.any((x) => x.subject.id == 'ayt-fiz'), isTrue);
    expect(plan.topicsNeeded, greaterThan(100));
    expect(plan.life.length, 7);
    // yedekten geri okunur
    final back = Settings.fromJson(jsonDecode(jsonEncode(s.settings.toJson())) as Map<String, dynamic>);
    expect(back.goal!.program, 'Uçak Mühendisliği');
    expect(back.goal!.rank, 1000);
  });

  test('kilit ve alarm: görev bitince açılır, oturuyorum kelimesi tanınır', () {
    final s = _state();
    s.updateSettings((x) => x.lockOn = true);
    final g = gateOf(s);
    expect(g.open, g.left <= 0);
    expect(isSitWord('Oturuyorum'), isTrue);
    expect(isSitWord(' OTURUYORUM! '), isTrue);
    expect(isSitWord('tamam oturuyorum'), isTrue);
    expect(isSitWord('oturmuyorum'), isFalse);
    s.updateSettings((x) {
      x.alarmOn = true;
      x.alarmTimes[DateTime.monday] = 16 * 60;
    });
    final mon = DateTime(2026, 12, 14, 16, 5);
    expect(alarmMinuteFor(s, mon), 960);
    expect(alarmDue(s, now: mon), isTrue);
    expect(alarmDue(s, now: DateTime(2026, 12, 14, 15, 50)), isFalse);
    // Haftalık programdaki bloğa alarm: o saatte çalar, kendi adı ve süresiyle.
    s.updateSettings((x) => x.alarmOn = false);
    final b = s.blocksOn(DateTime.monday).last;
    b.alarm = true;
    s.saveBlock(b);
    final slots = alarmsFor(s, mon);
    expect(slots.map((x) => x.minute), contains(b.start));
    final at = DateTime(2026, 12, 14, b.start ~/ 60, b.start % 60 + 1);
    expect(alarmDue(s, now: at), isTrue);
    expect(currentSlot(s, now: at)!.title, b.name);
    expect(currentSlot(s, now: at)!.detail, contains(fmtHm(b.end)));
    final back = RoutineBlock.fromJson(b.toJson());
    expect(back.alarm, isTrue);
    // Saat uygulaması için: önümüzdeki 7 günün alarmları etiketleriyle.
    final w = weekAlarms(s, from: mon);
    expect(w.length, 7);
    final monList = w['2026-12-14']!;
    expect(monList.any((e) => e[0] == b.start && (e[1] as String).startsWith('Çakır • ${b.name}')), isTrue);
    final st = buildStats(s);
    expect(st['gl'], isFalse); // kilit kaldırıldı
    expect(st.containsKey('gx'), isTrue);
  });

  test('eşitleme: iki cihazın verisi birleşir, hiçbiri ezilmez, silinen geri gelmez', () {
    final tablet = _state(), phone = _state();
    // Tablette çalışma kaydı ve bitmiş görev, telefonda ayrı bir deneme.
    tablet.logs.add(StudyLog(id: 'log-tablet', date: DateTime(2026, 12, 10), minutes: 90, questions: 60));
    final t = tablet.tasks.isNotEmpty ? tablet.tasks.first : null;
    if (t != null) t.done = true;
    phone.mockExams.add(MockExam(id: 'exam-phone', date: DateTime(2026, 12, 11), kind: 'TYT', name: 'Deneme', scores: {'tur': const Score(30, 4)}));
    tablet.updateSettings((x) => x.goal = Goal(program: 'Tıp', type: 'SAY', rank: 500));
    final a = tablet.backupJson(), b = phone.backupJson();
    final m1 = mergeBackups(a, b), m2 = mergeBackups(b, a);
    for (final m in [m1, m2]) {
      expect((m['logs'] as List).any((l) => l['id'] == 'log-tablet'), isTrue);
      expect((m['exams'] as List).any((x) => x['id'] == 'exam-phone'), isTrue);
      expect((m['settings'] as Map)['goal'], isNotNull);
      if (t != null) expect((m['tasks'] as List).firstWhere((x) => x['id'] == t.id)['dn'], isTrue);
    }
    // Birleşmiş veri iki cihaza yüklenince aynı olur, tekrar birleştirmek değiştirmez.
    phone.importBackup(jsonEncode(m1));
    expect(sameBackup(mergeBackups(phone.backupJson(), m1), phone.backupJson()), isTrue);
    // Telefonda silinen kayıt, tabletin eski verisiyle birleşince geri gelmez.
    phone.removeLog('log-tablet');
    final m3 = mergeBackups(phone.backupJson(), a);
    expect((m3['logs'] as List).any((l) => l['id'] == 'log-tablet'), isFalse);
  });

  test('yeni başlangıç: veriler kalır, biriken görevler silinir, program bugünden kurulur', () {
    final s = _state();
    final t0 = today();
    final topic = s.curriculum.exams.first.subjects[1].topics.first;
    s.setLevel(topic.id, 2);
    s.addLog(StudyLog(id: 'eski', date: addDays(t0, -3), subjectId: 'tyt-mat', minutes: 50, questions: 30));
    s.addLog(StudyLog(id: 'dun', date: addDays(t0, -1), subjectId: 'tyt-mat', minutes: 30));
    s.tasks.addAll([
      PlanTask(id: 'bitti', date: addDays(t0, -2), kind: TaskKind.study, title: 'a', minutes: 40, done: true),
      PlanTask(id: 'kaldi', date: addDays(t0, -2), kind: TaskKind.study, title: 'b', minutes: 40),
      PlanTask(id: 'elle', date: addDays(t0, -1), kind: TaskKind.custom, title: 'c', minutes: 20, auto: false),
      PlanTask(id: 'ileri', date: addDays(t0, 2), kind: TaskKind.custom, title: 'd', minutes: 20, auto: false),
      PlanTask(id: 'oto', date: addDays(t0, 1), kind: TaskKind.study, title: 'e', minutes: 40),
    ]);
    expect(s.streak, 3);
    expect(s.programDay, 0);

    final n = s.freshStart(program: true);
    expect(n, greaterThan(0));
    expect(s.selfPlan, isFalse);
    expect(s.programDay, 1);
    final ids = s.tasks.map((t) => t.id).toSet();
    expect(ids.containsAll(['bitti', 'ileri']), isTrue);
    expect(ids.intersection({'kaldi', 'elle', 'oto'}), isEmpty);
    expect(s.deleted.containsKey('kaldi'), isTrue);
    expect(s.missedCount, 0);
    expect(s.tasksOn(t0), isNotEmpty);
    // Veriler yerinde; seri bugünden sayılır.
    expect(s.logs, hasLength(2));
    expect(s.progress[topic.id]!.level, 2);
    expect(s.streak, 0);

    // Başlangıçtan önceki bir görev (örneğin başka cihazdan) birikmiş sayılmaz.
    s.tasks.add(PlanTask(id: 'eskicihaz', date: addDays(t0, -4), kind: TaskKind.study, title: 'x', minutes: 30));
    expect(s.missedCount, 0);

    // Günlük saat hedefi küçülünce plan da küçülür.
    int planned(AppState x) => x.tasks.where((t) => t.auto && !t.done && t.kind != TaskKind.exam).fold(0, (a, t) => a + t.minutes);
    final big = planned(s);
    s.settings.dailyMinutes = 60;
    s.freshStart();
    expect(planned(s), lessThan(big));

    // Başlangıç günü yedekte saklanır ve cihazlar arasında kaybolmaz.
    final a = s.backupJson();
    final s2 = _state()..importBackup(jsonEncode(a));
    expect(s2.settings.startDate, t0);
    final old = _state().backupJson()..['savedAt'] = DateTime.now().add(const Duration(minutes: 1)).toIso8601String();
    expect((mergeBackups(old, a)['settings'] as Map)['sd'], isNotNull);
  });

  test('sesle plan: söylenen her şey maddelere ayrılır, "yaptım" deyince tik atılır', () {
    final s = _state();
    final t0 = today();
    final r = parseDictation(
      'Kanka bugün 25 dakika geometri, üçgenler konusunda şu videoyu izleyeceğim. Hatta Rehber Matematik kanalından izlicem. '
      'Ondan sonra 40 dakika paragraf çalışacağım, 30 soru çözeceğim. Bir de yarım saat kimya tepkime hızı tekrar edeceğim anladın mı',
      s,
      planDefault: true,
    );
    expect(r.plans.length, 3);
    final geo = r.plans[0];
    expect(geo.minutes, 25);
    expect(geo.note, 'Üçgenler');
    expect(geo.detail, 'Üçgenler konusunda şu videoyu izle, Rehber Matematik kanalından izle');
    expect(activityOf(geo.detail)?.label, 'Video');
    expect(r.plans[1].minutes, 40);
    expect(r.plans[1].detail, 'Paragraf çalış, 30 soru çöz');
    expect(r.plans[2].minutes, 30);
    expect(r.plans[2].detail, contains('tekrar et'));
    expect(r.plans.every((e) => !fold(e.detail).contains('kanka') && !fold(e.detail).contains('anladin')), isTrue);
    expect(cleanSpoken('yirmi beş dakika video izlicem'), 'video izle');
    expect(cleanSpoken('fizik'), '');
    applyDictation(s, r);
    final picks = s.picksOn(t0);
    expect(picks.length, 3);
    expect(picks.first.detail, geo.detail);

    // Yaptıklarını anlat: uyan maddelere tik, yapamadığına dokunma.
    final d = parseDictation(
      'Üçgenler videosunu izledim. Paragraftan 30 soru çözdüm 24 doğru 6 yanlış. Kimya yapamadım.',
      s,
    );
    expect(d.done.where((e) => e.pickId != null).length, 2);
    applyDictation(s, d);
    expect(picks[0].closed, isTrue);
    expect(picks[1].closed, isTrue);
    expect(picks[2].closed, isFalse);
    final st = s.pickStats(t0);
    expect(st.of(picks[0]).minutes, 25); // süre söylenmedi: plandaki 25 dk
    expect(st.of(picks[1]).questions, 30);

    // Elle tik: kalan süre kayda geçer; tik kaldırılınca kayıt silinir.
    final before = s.logs.length;
    s.setPickDone(picks[2], true);
    expect(s.logs.length, before + 1);
    expect(s.pickStats(t0).of(picks[2]).minutes, 30);
    s.setPickDone(picks[2], false);
    expect(s.logs.length, before);
    expect(picks[2].closed, isFalse);

    // Ayrıntı yedekte kalır.
    final back = StudyPick.fromJson(picks[0].toJson());
    expect(back.detail, geo.detail);
    expect(back.logId, picks[0].logId);
  });

  test('denemeler: tarihçe, dosya/link, silip geri alma, AYT sekmesi ve kıyaslamalı sert uyarı', () {
    final s = _state();
    const fiz = 'ayt-fiz-11-newton-hareket-yasalari';
    const biy = 'ayt-biy-11-duyu-reseptorleri-ve-duyu-organlari';
    final a = MockExam(id: 'a', date: DateTime(2026, 12, 5), kind: 'AYT', name: 'A', scores: {'fiz': const Score(3, 4, 10)}, missed: {fiz: 2, biy: 1});
    final b = MockExam(id: 'b', date: DateTime(2026, 12, 19), kind: 'AYT', name: 'B', scores: {'fiz': const Score(3, 4, 10)}, missed: {fiz: 3});
    s.saveMockExam(a);
    expect(s.examTab, 'AYT');
    s.saveMockExam(b);
    expect(a.addedAt, isNotNull);
    expect(b.editedAt, isNull);

    // Arada Newton'a hiç çalışılmadı: sert uyarı.
    final w = examWarnings(s, b, now: DateTime(2026, 12, 22));
    expect(w.first.level, WarnLevel.harsh);
    expect(w.first.topicId, fiz);
    expect(w.first.text, contains('bir dakika bile çalışmamışsın'));
    expect(w.any((x) => x.level == WarnLevel.good && x.topicId == biy), isTrue);
    // Eski denemede: sonraki denemede de kaçtığı söylenir.
    expect(examWarnings(s, a, now: DateTime(2026, 12, 22)).first.text, contains('Sonraki denemede'));
    // Analizi yapılmamış deneme.
    final c = MockExam(id: 'c', date: DateTime(2026, 12, 20), kind: 'TYT', name: 'C', scores: {'mat': const Score(10, 5)});
    s.saveMockExam(c);
    expect(examWarnings(s, c).first.text, contains('analizini yapmamışsın'));

    // Arada çalışınca ton yumuşar.
    s.addLog(StudyLog(id: 'l1', date: DateTime(2026, 12, 10, 18), topicId: fiz, minutes: 45, questions: 20, correct: 12, wrong: 8));
    expect(examWarnings(s, b).firstWhere((x) => x.topicId == fiz).level, WarnLevel.warn);

    // Link ve dosya bilgisi düzenlemede kaybolmaz, yedekte kalır.
    b
      ..pdfUrl = 'https://example.com/sinav.pdf'
      ..videoUrl = 'https://youtube.com/watch?v=x'
      ..fileKey = 'exam-1'
      ..fileName = 'kitapcik.pdf';
    s.updateMockExam(b);
    s.saveMockExam(MockExam(id: 'b', date: b.date, kind: 'AYT', name: 'B2', scores: b.scores, missed: b.missed));
    final b2 = s.mockExams.firstWhere((m) => m.id == 'b');
    expect(b2.pdfUrl, 'https://example.com/sinav.pdf');
    expect(b2.fileName, 'kitapcik.pdf');
    expect(b2.editedAt, isNotNull);
    final back = MockExam.fromJson(b2.toJson());
    expect(back.videoUrl, b2.videoUrl);
    expect(back.addedAt, b2.addedAt);

    // Sil, geri al.
    final copy = MockExam.fromJson(b2.toJson()..['id'] = 'b-geri');
    s.removeMockExam('b');
    expect(s.mockExams.any((m) => m.id == 'b'), isFalse);
    s.restoreMockExam(copy);
    expect(s.mockExams.where((m) => m.kind == 'AYT').length, 2);
  });

  test('eksikleri kapatınca: tam sınava oranlanır, sıralama iyileşir, adımlar birikir', () {
    final s = _state();
    // Daha çok net → daha iyi sıralama ve puan (gerçek YÖK Atlas verisi, OBP o sıranın medyanı).
    final lo = rankForNets('SAY', 40, 10), hi = rankForNets('SAY', 95, 57);
    expect(hi.rank, lessThan(lo.rank));
    expect(hi.score, greaterThan(lo.score));
    // 95 TYT + 57 AYT: 2024–2025'te bu netlerle yerleşenler ~15–35 bininci sıradaydı.
    expect(hi.rank, inInclusiveRange(15000, 35000));

    s.saveMockExam(MockExam(id: 't', date: DateTime(2026, 12, 5), kind: 'TYT', name: 'T', scores: {'mat': const Score(11, 6, 30), 'fen': const Score(11, 9, 30)}));
    final ayt = MockExam(
      id: 'a',
      date: DateTime(2026, 12, 19),
      kind: 'AYT',
      name: 'A',
      scores: {'mat': const Score(7, 2, 30), 'fiz': const Score(3, 4, 10), 'kim': const Score(5, 3, 10), 'biy': const Score(2, 6, 10)},
      missed: {'ayt-fiz-11-surtunme-kuvveti': 2, 'ayt-mat-11-iki-nicel-degiskenli-veriler': 17},
    );
    s.saveMockExam(ayt);
    final a = analyzeExam(s, ayt);
    final pr = projectGaps(s, a)!;
    expect(pr.scale, closeTo(80 / 60, 0.001));
    expect(pr.aytNow, closeTo(6.5 * 40 / 30 + 2 * 14 / 10 + 4.25 * 13 / 10 + 0.5 * 13 / 10, 0.01));
    // Son TYT denemesinden, bölüm bölüm tam sınava oranlı; girilmeyen Türkçe/Sosyal ortalama oranla.
    expect(pr.tytNow, closeTo(9.5 * 40 / 30 + 8.75 * 20 / 30 + (9.5 * 40 / 30 + 8.75 * 20 / 30) / 60 * 60, 0.01));
    expect(pr.after.rank, lessThan(pr.now.rank));
    expect(pr.steps.length, 2);
    // YKS'de bir konudan en fazla ~2 soru: 17 soru kaçsa da kazanç sınırlı.
    expect(pr.steps.last.gain, lessThanOrEqualTo(4));
    expect(pr.aytAfter - pr.aytNow, closeTo(pr.steps.last.gain, 0.001));
    expect(pr.steps.last.rank, pr.after.rank);
    expect(pr.steps.first.hours, lessThanOrEqualTo(pr.steps.last.hours));
  });

  test('sonuç metni: AYT bölümünden yapıştırılan, metinde TYT yazsa da AYT\'ye girer', () {
    final s = _state();
    const text = '#ÇAKIR-DENEME\nad: OBA Deneme-1\nsinav: TYT\ntarih: 2026-12-05\n'
        'Temel Matematik: 30 soru 11 D 6 Y\nFen Bilimleri: 30 soru 11 D 9 Y\nFizik: 10 soru 3 D 4 Y\n'
        'eksik: ayt-fiz-11-newton-hareket-yasalari x2';
    final skipped = <String>[];
    final m = parseExamText(s, text, kind: 'AYT', skipped: skipped);
    expect(m.kind, 'AYT');
    expect(m.scores['mat']!.correct, 11); // Temel Matematik → Matematik
    expect(m.scores['fiz']!.wrong, 4);
    expect(skipped, contains('fen bilimleri'));
    // Sekme verilmezse metindeki tür geçerli; "AYT (Sayısal)" da AYT okunur.
    expect(parseExamText(s, text).kind, 'TYT');
    expect(parseExamText(s, text.replaceFirst('sinav: TYT', 'Sınav: AYT (Sayısal)')).kind, 'AYT');
  });

  test('analiz kâğıdı: alt testler okunur, deneme ve bugüne kadar PDF\'i üretilir', () async {
    final s = _state();
    const text = '#ÇAKIR-DENEME\nad: Deniz TYT-1\nsinav: TYT\ntarih: 2026-12-10\n'
        'Türkçe: 40 soru 26 D 11 Y\nTemel Matematik: 40 soru 2 D 5 Y\n'
        'Tarih: 5 soru 2 D 3 Y\nCoğrafya: 5 soru 1 D 2 Y\nFelsefe: 5 soru 2 D 2 Y\nDin Kültürü: 5 soru 5 D 0 Y\n'
        'Fizik: 7 soru 0 D 7 Y\nKimya: 7 soru 3 D 0 Y\nBiyoloji: 6 soru 2 D 2 Y\n'
        'eksik: tyt-mat-9-deneysel-olasilik x2';
    final m = parseExamText(s, text);
    expect(m.date, DateTime(2026, 12, 10)); // "Tarih:" alt testi tarihi bozmaz
    expect(m.sub.length, 7);
    expect(m.scores['sos']!.correct, 10);
    expect(m.scores['fen']!.wrong, 9);
    expect(m.scores['fen']!.total, isNull); // 7+7+6 = 20, standart
    expect(m.net, 35);
    s.saveMockExam(m);
    // Düzenleyici alt testleri bilmez; bölüm aynıysa alt testler korunur.
    s.saveMockExam(MockExam(id: m.id, date: m.date, kind: 'TYT', name: m.name, scores: Map.of(m.scores), missed: Map.of(m.missed)));
    expect(s.mockExams.single.sub.length, 7);
    expect(MockExam.fromJson(s.mockExams.single.toJson()).sub['tyt-fiz']!.wrong, 7);

    ByteData font(String w) => ByteData.sublistView(File('assets/fonts/Jakarta-$w.ttf').readAsBytesSync());
    final f = ReportFonts(font('400'), font('700'), font('800'));
    final one = await examReportPdf(s, s.mockExams.single, f);
    final all = await allExamsReportPdf(s, f);
    expect(String.fromCharCodes(one.take(4)), '%PDF');
    expect(String.fromCharCodes(all.take(4)), '%PDF');
    expect(reportFileName(m), 'CAKIR_Analiz_deniz-tyt-1_2026-12-10.pdf');
  });

  test('yol haritası: tüm denemeler birleşir, kapatılan konu kazanca yazılır, sıralama adım adım iner', () {
    final s = _state();
    expect(roadmap(s), isNull);
    s.saveMockExam(MockExam(id: 't', date: DateTime(2026, 10, 23), kind: 'TYT', name: 'T', scores: {
      'tur': const Score(26, 11), 'sos': const Score(10, 7), 'mat': const Score(2, 5), 'fen': const Score(5, 9),
    }, missed: {'tyt-mat-9-deneysel-olasilik': 2, 'tyt-mat-9-algoritma-temelli-problemler': 3}));
    s.saveMockExam(MockExam(id: 'a1', date: DateTime(2026, 12, 5), kind: 'AYT', name: 'A1', scores: {
      'mat': const Score(11, 6, 30), 'fiz': const Score(3, 4, 10), 'kim': const Score(3, 2, 10), 'biy': const Score(5, 3, 10),
    }, missed: {'ayt-fiz-11-newton-hareket-yasalari': 2, 'ayt-mat-11-dortgenlerin-ozellikleri': 11}));
    s.saveMockExam(MockExam(id: 'a2', date: DateTime(2026, 12, 19), kind: 'AYT', name: 'A2', scores: {
      'mat': const Score(7, 2, 30), 'fiz': const Score(3, 4, 10), 'kim': const Score(5, 3, 10), 'biy': const Score(2, 6, 10),
    }, missed: {'ayt-fiz-11-newton-hareket-yasalari': 3}));

    final now = DateTime(2026, 12, 22, 20);
    final r = roadmap(s, now: now)!;
    expect(r.history.length, 3);
    expect(r.tytNow, 35); // TYT tam sınav
    expect(r.aytNow, closeTo(6.5 * 40 / 30 + 2 * 14 / 10 + 4.25 * 13 / 10 + 0.5 * 13 / 10, 0.01)); // son AYT
    expect(r.closed, isEmpty);
    expect(r.steps.length, 4);
    // İki denemede kaçan Newton öne alınır; sıralama her adımda iyileşir.
    final newton = r.steps.firstWhere((x) => x.gap.topic.id == 'ayt-fiz-11-newton-hareket-yasalari');
    expect(newton.gap.exams, 2);
    for (var i = 1; i < r.steps.length; i++) {
      expect(r.steps[i].rank, lessThanOrEqualTo(r.steps[i - 1].rank));
      expect(r.steps[i].finish.isBefore(r.steps[i - 1].finish), isFalse);
    }
    expect(r.after.rank, lessThan(r.now.rank));

    // Newton'u son denemeden sonra çalışıp bitirince "kapattıkların"a geçer.
    s.addLog(StudyLog(id: 'l', date: DateTime(2026, 12, 21), topicId: 'ayt-fiz-11-newton-hareket-yasalari', minutes: 60, questions: 30, correct: 25, wrong: 5));
    s.setStatus('ayt-fiz-11-newton-hareket-yasalari', TopicStatus.done);
    final r2 = roadmap(s, now: now)!;
    expect(r2.closed.single.topic.id, 'ayt-fiz-11-newton-hareket-yasalari');
    expect(r2.steps.length, 3);
    expect(r2.banked, greaterThan(0));
    expect(r2.withBanked.rank, lessThan(r2.now.rank));
    expect(r2.after.rank, lessThanOrEqualTo(r2.withBanked.rank)); // kalanlar da kapanınca daha da iyi
  });

  test('konu yüzdesi: denemede kaçınca kademeli düşer, çalıştıkça geri gelir', () {
    final s = _state();
    final t = s.curriculum.topicById['tyt-mat-9-deneysel-olasilik']!;
    final other = s.curriculum.topicById['tyt-mat-9-algoritma-temelli-problemler']!;
    s.setLevel(t.id, 3); // %75
    s.setLevel(other.id, 3);
    expect(s.masteryOf(t), 0.75);
    final before = s.subjectProgress(t.subject).mastery;

    // Seviyeyi girdikten sonra eklenen deneme: 3 soru kaçtı → %31 düşüş.
    s.saveMockExam(MockExam(id: 'e1', date: DateTime(2026, 12, 1), kind: 'TYT', name: 'A', scores: {'mat': const Score(10, 5)}, missed: {t.id: 3}));
    expect(s.examHit(t.id).penalty, closeTo(0.31, 0.001));
    expect(s.masteryOf(t), closeTo(0.75 * 0.69, 0.001));
    expect(s.baseMasteryOf(t), 0.75);
    expect(s.masteryOf(other), 0.75); // kaçmayan konu düşmez
    expect(s.subjectProgress(t.subject).mastery, lessThan(before));

    // İkinci denemede de kaçınca katlanır.
    s.saveMockExam(MockExam(id: 'e2', date: DateTime(2026, 12, 8), kind: 'TYT', name: 'B', scores: {'mat': const Score(12, 5)}, missed: {t.id: 1}));
    final two = s.masteryOf(t);
    expect(two, lessThan(0.75 * 0.69));
    expect(s.examHit(t.id).exams, 2);

    // Son denemeden sonra 30 soru + 2 saat: düşüşler büyük ölçüde kalkar.
    s.addLog(StudyLog(id: 'l1', date: DateTime(2026, 12, 10), topicId: t.id, minutes: 120, questions: 30, correct: 24, wrong: 6));
    expect(s.masteryOf(t), greaterThan(two));
    expect(s.examHit(t.id).penalty, lessThan(0.15));
  });

  test('konu videosu: Gemini cevabı yapıştırılınca konulara sabitlenir, yoksa YouTube araması', () {
    final s = _state();
    final t = s.curriculum.topicById['ayt-mat-11-dortgenlerin-ozellikleri']!;
    expect(s.videoFor(t).pinned, isFalse);
    expect(s.videoFor(t).url, startsWith('https://www.youtube.com/results?search_query='));
    const reply = '#ÇAKIR-VİDEO\n'
        '1. ayt-mat-11-dortgenlerin-ozellikleri | https://example.com/v1 | 34 dk | Kanal – Dörtgenler\n'
        'yok-boyle-konu | https://example.com/v2 | 10 | X\n'
        'ayt-fiz-11-newton-hareket-yasalari | linksiz | 20 | Y';
    expect(importVideos(s, reply), 1);
    final v = s.videoFor(t);
    expect(v.pinned, isTrue);
    expect(v.url, 'https://example.com/v1');
    expect(v.minutes, 34);
    expect(v.label, 'Kanal – Dörtgenler');
    // Senkron/yedek için JSON'a yazılır.
    expect(TopicProgress.fromJson(s.progressOf(t.id).toJson()).videoMin, 34);
  });

  test('ajandaya koy: gün saat hedefini aşmaz, aynı konu iki kez konmaz', () {
    final s = _state();
    s.settings.dailyMinutes = 180;
    final ts = s.curriculum.exams.first.subjects.first.topics.take(8).toList();
    scheduleGaps(s, ts);
    scheduleGaps(s, ts); // ikinci basış bir şey eklemez
    final mine = s.tasks.where((t) => t.title.startsWith('Deneme eksiği')).toList();
    expect(mine.length, 8);
    final byDay = <DateTime, int>{};
    for (final t in mine) {
      byDay[t.date] = (byDay[t.date] ?? 0) + t.minutes;
    }
    expect(byDay.values.every((m) => m <= 180), isTrue);
  });

  test('haftalık plan: planlama gününden başlar, ilerleme kayıtlardan hesaplanır', () {
    final s = _state();
    s.settings.planDay = today().weekday; // bugün planlama günü
    expect(s.isPlanDay, isTrue);
    expect(s.thisWeek, isNull);
    final t = s.curriculum.topicById['ayt-mat-11-dortgenlerin-ozellikleri']!;
    final par = s.curriculum.exams.first.subjects.first.topics.firstWhere((x) => x.id.contains('paragraf'));
    s.saveWeek(WeekPlan(start: planWeekStart(s, today()), dailyMinutes: 180, goals: [
      WeekGoal(id: 'a', kind: WeekKind.paragraph, title: 'Paragraf', target: 20),
      WeekGoal(id: 'b', kind: WeekKind.topic, title: t.name, topicId: t.id, target: 40),
      WeekGoal(id: 'c', kind: WeekKind.exam, title: 'TYT', examKind: 'TYT'),
    ]));
    final w = s.thisWeek!;
    expect(sameDay(w.start, today()), isTrue);
    expect(s.weekSummary(w).done, 0);
    s.addLog(StudyLog(id: 'l1', date: today(), topicId: par.id, minutes: 25, questions: 20, correct: 17, wrong: 3));
    s.addLog(StudyLog(id: 'l2', date: today(), topicId: t.id, minutes: 60, questions: 20, correct: 14, wrong: 6));
    final pg = s.goalStatus(w, w.goals[0]);
    expect(pg.days![0], isTrue);
    expect(pg.days![1], isNull); // gelecek gün
    expect(s.goalStatus(w, w.goals[1]).value, 0.5);
    s.saveMockExam(MockExam(id: 'm', date: today(), kind: 'TYT', name: 'X', scores: {'tur': const Score(30, 5)}));
    expect(s.goalStatus(w, w.goals[2]).done, isTrue);
    // JSON'a yazılır.
    final back = AppState()..curriculum = s.curriculum;
    expect(s.toJson()['wk'], isNotNull);
    expect(WeekPlan.fromJson((s.toJson()['wk'] as List).first as Map<String, dynamic>).goals.length, 3);
    expect(back.weekPlans, isEmpty);
  });

  test('kronometre: duraklat, ileri-geri al, bölüm ayır; kayıt alanları JSON\'a yazılır', () {
    final s = _state();
    s.swAdjust(30 * 60);
    expect(s.swSeconds, 1800);
    s.swLap();
    s.swAdjust(20 * 60);
    expect(s.swLaps, [1800]);
    s.swAdjust(-25 * 60); // bölümün gerisine düşünce bölüm silinir
    expect(s.swSeconds, 1500);
    expect(s.swLaps, isEmpty);
    expect(s.toJson()['sw'], isNotNull);
    s.swReset();
    expect(s.swActive, isFalse);
    final l = StudyLog(id: 'x', date: DateTime(2026, 12, 23), topicId: 't', minutes: 30, questions: 20, correct: 15, wrong: 5, kind: 'kitap', kazanim: 'K1', mood: 4, rating: 3);
    final b = StudyLog.fromJson(l.toJson());
    expect((b.kind, b.kazanim, b.mood, b.rating), ('kitap', 'K1', 4, 3));
  });

  test('sıralama motoru: gerçek YÖK Atlas programlarıyla karşılaştırma, OBP 0,12 ve kırık 0,06', () {
    _state();
    final tm = YksData.instance!.model('SAY');
    for (final yr in tm.yearList) {
      final y = tm.years[yr]!;
      expect(y.r2, greaterThan(0.99));
      for (final c in y.checks) {
        final pred = y.examScore(c.nets) + c.obp * 0.12;
        final rank = y.rankAt(pred);
        final dS = pred - c.score, dR = rank / c.rank - 1;
        // ignore: avoid_print
        print('DOGRULAMA $yr | ${c.university} – ${c.program} | gerçek ${c.score.toStringAsFixed(2)} / ${c.rank} | '
            'model ${pred.toStringAsFixed(2)} / ${rank.round()} | sapma ${dS >= 0 ? '+' : ''}${dS.toStringAsFixed(2)} puan, '
            '${dR >= 0 ? '+' : ''}${(dR * 100).toStringAsFixed(1)}% sıra | kırık OBP ile: ${(pred - c.obp * 0.06).toStringAsFixed(2)} / ${y.rankAt(pred - c.obp * 0.06).round()}');
        expect(dS.abs(), lessThan(6));
        expect(dR.abs(), lessThan(0.15));
        // Kırık OBP: aynı netlerle puan OBP×0,06 düşer, sıra kötüleşir.
        expect(y.rankAt(pred - c.obp * 0.06), greaterThan(rank));
      }
    }
    // İki farklı net + OBP senaryosu (simülatör, iki yılın aralığı)
    for (final sc in [
      (name: 'orta', nets: {'tyt-tur': 25.0, 'tyt-sos': 10.0, 'tyt-mat': 15.0, 'tyt-fen': 6.0, 'ayt-mat': 10.0, 'ayt-fiz': 3.0, 'ayt-kim': 3.0, 'ayt-biy': 4.0}),
      (name: 'iyi', nets: {'tyt-tur': 33.0, 'tyt-sos': 15.0, 'tyt-mat': 30.0, 'tyt-fen': 14.0, 'ayt-mat': 28.0, 'ayt-fiz': 8.0, 'ayt-kim': 8.0, 'ayt-biy': 8.0}),
    ]) {
      final n = simulateRank(tm, sc.nets, obp: 385);
      final k = simulateRank(tm, sc.nets, obp: 385, broken: true);
      final z = simulateRank(tm, sc.nets, obp: 250);
      // ignore: avoid_print
      print('SENARYO ${sc.name} | OBP 385×0,12 (+${n.obpPoints.toStringAsFixed(1)}): ${n.scoreMid.toStringAsFixed(1)} puan, sıra ${n.best}–${n.worst} (orta ${n.mid}) | '
          'kırık 385×0,06 (+${k.obpPoints.toStringAsFixed(1)}): ${k.scoreMid.toStringAsFixed(1)} puan, ${k.best}–${k.worst} (orta ${k.mid}) | '
          'OBP 250: orta ${z.mid} | yıl yıl ${n.byYear.map((y, v) => MapEntry(y, '${v.$1.toStringAsFixed(1)}/${v.$2}'))}');
      expect(n.best, lessThanOrEqualTo(n.mid));
      expect(n.mid, lessThanOrEqualTo(n.worst));
      expect(k.mid, greaterThan(n.mid));
      expect(n.obpPoints, closeTo(46.2, 0.01));
      expect(k.obpPoints, closeTo(23.1, 0.01));
      // 1 net: kaç puan, kaç kişi
      final one = oneNet(tm, sc.nets, 385, 'ayt-mat');
      // ignore: avoid_print
      print('1 NET (${sc.name}) AYT Mat: +${one.points.toStringAsFixed(2)} puan ≈ ${one.people} kişi | diploma 1 puan = +0,6 puan');
      expect(one.points, greaterThan(2));
      expect(one.people, greaterThan(0));
    }
  });

  test('konu kazancı: soru sıklığından, aynı soru iki kez sayılmaz, OBP diploma tahmini', () {
    final s = _state();
    // Ders başına konuların yıllık soru toplamı dersin soru sayısını geçmez.
    for (final ex in s.curriculum.exams) {
      for (final sb in ex.subjects) {
        final sum = sb.topics.fold(0.0, (a, t) => a + topicFreq(s, t).perExam);
        expect(sum, lessThanOrEqualTo((yksQuestions[sb.id] ?? 0) + 1e-6), reason: sb.id);
      }
    }
    final par = topicFreq(s, s.curriculum.topicById['tyt-tur-0-paragrafta-ana-dusunce-ve-konu']!);
    expect(par.compiled, isTrue);
    expect(par.perExam, closeTo(187 / 9 / 4, 0.001));
    // Bölüm başına kazanç boş kalan neti geçemez.
    final capped = capGains({'ayt-fiz': 13.0}, [GainItem('ayt-fiz', .8, .5, 1.2), GainItem('ayt-fiz', .8, .5, 1.2)]);
    expect(capped.fold(0.0, (a, g) => a + g.hi), lessThanOrEqualTo(1.0 + 1e-9));
    // Diploma: 9–10. sınıf 70, 11. sınıf 84 → 12. sınıf 84 varsayılır → 77; OBP 385.
    s.updateSettings((x) => x.grades.addAll({9: 70, 10: 70, 11: 84}));
    expect(s.settings.diplomaEstimate!.$1, closeTo(77, 1e-9));
    expect(s.settings.diplomaEstimate!.$2, isTrue);
    expect(s.settings.obp, closeTo(385, 1e-9));
    final back = Settings.fromJson(jsonDecode(jsonEncode(s.settings.toJson())) as Map<String, dynamic>);
    expect(back.grades[11], 84);
    // Senaryolar: A her zaman, B tamamlanan konu varsa, C hedef varsa.
    s.saveMockExam(MockExam(id: 't', date: DateTime(2026, 12, 1), kind: 'TYT', name: 'T', scores: {
      'tur': const Score(26, 11), 'sos': const Score(10, 7), 'mat': const Score(12, 5), 'fen': const Score(5, 9),
    }));
    s.saveMockExam(MockExam(id: 'a', date: DateTime(2026, 12, 2), kind: 'AYT', name: 'A', scores: {
      'mat': const Score(8, 6), 'fiz': const Score(3, 4), 'kim': const Score(3, 2), 'biy': const Score(5, 3),
    }, missed: {'ayt-fiz-11-cembersel-hareket': 2}));
    s.addLog(StudyLog(id: 'l', date: DateTime(2026, 12, 10), topicId: 'ayt-kim-11-ph-hesaplamalari', minutes: 90, questions: 40, correct: 30, wrong: 10));
    s.setStatus('ayt-kim-11-ph-hesaplamalari', TopicStatus.done);
    s.updateSettings((x) => x.goal = Goal(program: 'Bilgisayar Mühendisliği', type: 'SAY', rank: 50000));
    final r = simulate(s, now: DateTime(2026, 12, 20), draws: 400)!;
    expect(r.obpAssumed, isFalse);
    expect(r.obp, 385);
    expect(r.bDone!.gains.single.topic.id, 'ayt-kim-11-ph-hesaplamalari');
    expect(r.bDone!.range.mid, lessThanOrEqualTo(r.a.range.mid));
    expect(r.bPlan!.gains.any((g) => g.topic.id == 'ayt-fiz-11-cembersel-hareket'), isTrue);
    expect(r.c!.range.mid, lessThan(r.a.range.mid));
    expect(r.c!.range.mid, inInclusiveRange(25000, 100000));
  });

  test('kronometre kaydı: bölüm toplamı ölçülen süreye eşit, sesle doldurma, not ve kazanım istatistiği', () {
    // 25:40'ta bölüm, 52:10'da bölüm, toplam 1:20:31 → 26 + 26 + 29 = 81 dk (yuvarlama birikimli)
    final m = segmentMinutes([25 * 60 + 40, 52 * 60 + 10], 80 * 60 + 31);
    expect(m.fold(0, (a, b) => a + b), (4831 / 60).round());
    expect(m.every((x) => x >= 1), isTrue);
    final s = _state();
    final v = parseVoiceFill('AYT fizik çembersel hareket kitaptan 20 soru çözdüm 15 doğru 3 yanlış, yorgunum ama verimliydi', s);
    expect(v.topicId, 'ayt-fiz-11-cembersel-hareket');
    expect(v.questions, 20);
    expect(v.correct, 15);
    expect(v.wrong, 3);
    expect(v.kind, 'kitap');
    expect(v.mood, 2);
    expect(v.rating, 3);
    final v2 = parseVoiceFill('40 dakika konu anlatım videosu izledim harika hissediyorum çok verimli', s);
    expect(v2.minutes, 40);
    expect(v2.kind, 'video');
    expect(v2.mood, 5);
    expect(v2.rating, 4);
    // Not + kazanım JSON'a yazılır, kazanım istatistiği toplanır, hafta hedefi ve konu istatistiği işler.
    final log = StudyLog(id: 'x', date: DateTime.now(), topicId: 'ayt-fiz-11-cembersel-hareket', subjectId: 'ayt-fiz', minutes: 30, questions: 20, correct: 15, wrong: 3, kind: 'kitap', kazanim: 'FİZ.11.1.9', mood: 2, rating: 3, note: 'açısal hız');
    final back = StudyLog.fromJson(jsonDecode(jsonEncode(log.toJson())) as Map<String, dynamic>);
    expect(back.note, 'açısal hız');
    s.addLog(back);
    expect(s.kazanimStats('ayt-fiz-11-cembersel-hareket')['FİZ.11.1.9']!.questions, 20);
    expect(s.statsOf('ayt-fiz-11-cembersel-hareket').correct, 15);
  });

  test('günün asgarisi: paragraf ve geometri kayıtlardan dolar; spor ölçümleri toplu okunur', () {
    final s = _state();
    final now = DateTime.now();
    s.addLog(StudyLog(id: 'p1', date: now, topicId: 'tyt-tur-0-paragrafta-ana-dusunce-ve-konu', minutes: 25, questions: 18));
    final geo = s.curriculum.topicById.values.firstWhere((t) => t.unit.name == 'Geometrik Şekiller');
    s.addLog(StudyLog(id: 'g1', date: now, topicId: geo.id, minutes: 35, questions: 8));
    final st = s.dailyMinStatus();
    expect(st.parQ, 18);
    expect(st.parM, 25);
    expect(st.geoM, 35);
    expect(s.dmin.parMinM >= 30 && s.dmin.geoMinM >= 30, isTrue);
    final rows = parseBodyLines('01.12.2026 72,4 84 18\n2026-12-08 71.9 83\nboş satır yok');
    expect(rows.length, 2);
    expect(rows[0].kg, 72.4);
    expect(rows[0].fat, 18);
    expect(rows[1].waist, 83);
    // JSON gidiş-dönüş
    s.addSportLog(SportLog(id: 'sp', date: now, routine: 'mini', seconds: 240, steps: 5, total: 5));
    s.addBodyLog(BodyLog(id: 'b1', date: DateTime(2026, 12, 1), kg: 72.4, waist: 84));
    final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
    expect((j['spl'] as List).length, 1);
    expect((j['bdy'] as List).first['kg'], 72.4);
    expect(j['settings']['dmn']['pm0'], 30);
  });
}
