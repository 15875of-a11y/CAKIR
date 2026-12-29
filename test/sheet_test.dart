import 'dart:convert';

import 'package:cakir/daily.dart';
import 'package:cakir/dictation.dart' show matchStudyText;
import 'package:cakir/models.dart';
import 'package:cakir/sheet.dart';
import 'package:cakir/sync_merge.dart';
import 'package:cakir/util.dart';
import 'package:cakir/week.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

const oba = '''Hedefler: Konu çalışması → sınava yönelik; Tekrar testleri

Pazartesi:
- 20 paragraf
- Fizik → Newton konu tekrarı, 3 test
- Biyoloji → Duyu Organları tekrar, 3 test

Salı:
- 20 paragraf
- Fizik → Newton konu, 3 test
- Biyoloji → Sinir Sistemi konu tekrarı, 3 test

Çarşamba:
- 20 paragraf
- Kimya → Hız konu videosu, 3/4 test

Perşembe: 20 paragraf; Kimya → Hız 2 test; Matematik → Trigonometri 2 test

Cuma:
- 20 paragraf
- Fizik → Çembersel Hareketler video-tekrar, 4/5 test
- Biyoloji → Kemik-Doku 2 test

Cumartesi:
- 20 paragraf
- 20 Geometri

Pazar:
- 20 paragraf
- Kimya → Denge tekrar, 3 test
- Matematik → Trigonometri 4 test''';

void main() {
  test('dershane çizelgesi metinden okunur', () {
    final s = makeTestState();
    final mon = DateTime(2026, 12, 28);
    final w = parseSheetText(oba, s, start: mon);
    expect(w.items.length, 19);
    expect(w.goals, contains('Konu çalışması'));
    expect([for (var d = 0; d < 7; d++) w.itemsOn(d).length], [3, 3, 2, 3, 3, 2, 3]);
    final par = w.itemsOn(0).first;
    expect(par.kind, SheetKind.paragraf);
    expect(par.questions, 20);
    final newton = w.itemsOn(0)[1];
    expect(newton.kind, SheetKind.topic);
    expect(newton.tests, 3);
    expect(newton.topicId, contains('newton'));
    expect(w.itemsOn(5)[1].kind, SheetKind.geometri);
    final hiz = w.itemsOn(2)[1];
    expect(hiz.tests, 3);
    expect(hiz.video, isTrue);
    expect(hiz.topicId, contains('hiz'));
    expect(w.itemsOn(4)[2].topicId, contains('kemik'));
    expect(w.itemsOn(6)[1].topicId, contains('denge'));
    // Metne geri çevirip okununca aynı kalır.
    final again = parseSheetText(sheetToText(w), s, start: mon, old: w);
    expect(again.items.length, 19);
    expect(again.goals, w.goals);
  });

  test('hafta cumartesiden: cumartesi verilen çizelge bu haftanındır, cuma girilen gelecek haftanın', () {
    expect(defaultSheetWeek(DateTime(2026, 12, 26)), DateTime(2026, 12, 26)); // Cmt
    expect(defaultSheetWeek(DateTime(2026, 12, 27)), DateTime(2026, 12, 26)); // Paz
    expect(defaultSheetWeek(DateTime(2026, 12, 30)), DateTime(2026, 12, 26)); // Çar
    expect(defaultSheetWeek(DateTime(2027, 1, 1)), DateTime(2027, 1, 2)); // Cuma
    // Pazartesi başlayan düzende pazar girilen çizelge gelecek haftanın.
    expect(defaultSheetWeek(DateTime(2026, 12, 27), DateTime.monday), DateTime(2026, 12, 28));
  });

  test('cumartesi başlayan çizelge: günler cumartesiden sıralanır; pazar soruları bu haftaya sayılır', () {
    final s = makeTestState();
    final sat = DateTime(2026, 12, 26);
    final w = parseSheetText(oba, s, start: sat);
    expect(w.items.length, 19);
    expect([for (var d = 0; d < 7; d++) w.itemsOn(d).length], [2, 3, 3, 3, 2, 3, 3]);
    expect(w.itemsOn(0)[1].kind, SheetKind.geometri); // Cumartesi
    expect(sheetDayName(w, 0), 'Cumartesi');
    expect(sheetDayName(w, 2), 'Pazartesi');
    final txt = sheetToText(w);
    expect(txt.indexOf('Cumartesi:') < txt.indexOf('Pazartesi:'), isTrue);
    final again = parseSheetText(txt, s, start: sat, old: w);
    expect([for (var d = 0; d < 7; d++) again.itemsOn(d).length], [2, 3, 3, 3, 2, 3, 3]);
    s.saveSheet(w);
    s.addLog(StudyLog(id: 'p1', date: DateTime(2026, 12, 27, 15), subjectId: 'tyt-tur', minutes: 25, questions: 20, note: 'paragraf'));
    s.addLog(StudyLog(id: 'p0', date: DateTime(2026, 12, 25, 15), subjectId: 'tyt-tur', minutes: 25, questions: 20, note: 'paragraf'));
    final r = sheetReport(s, s.sheetFor(sat)!);
    expect(r.items[w.itemsOn(1).first.id]!.done, isTrue); // Pazar 20 paragraf
    expect(r.items[w.itemsOn(0).first.id]!.done, isFalse); // Cumartesi paragrafı yok (cuma bu haftaya sayılmaz)
  });

  test('hafta başı cumartesiye geçince eski çizelge ve plan yeni haftaya taşınır', () {
    final s = makeTestState();
    s.settings.planDay = DateTime.sunday;
    final mon = DateTime(2026, 12, 28);
    final w = parseSheetText(oba, s, start: mon);
    s.saveSheet(w);
    s.weekPlans.add(WeekPlan(start: DateTime(2026, 12, 27), dailyMinutes: 180, goals: [WeekGoal(id: 'g', kind: WeekKind.custom, title: 'X')]));
    s.setWeekStartDay(DateTime.saturday);
    expect(s.settings.planDay, DateTime.saturday);
    final sh = s.sheets.single;
    expect(sh.id, w.id);
    expect(sh.start, DateTime(2026, 12, 26));
    expect(sh.items.length, 19);
    final newton = sh.items.firstWhere((x) => x.id == w.itemsOn(0)[1].id);
    expect(addDays(sh.start, newton.day), DateTime(2026, 12, 28)); // pazartesi maddesi yine pazartesi
    final geo = sh.items.firstWhere((x) => x.kind == SheetKind.geometri);
    expect(addDays(sh.start, geo.day), DateTime(2026, 12, 26)); // cumartesi maddesi haftanın başında
    expect(s.weekPlans.single.start, DateTime(2026, 12, 26));
    expect(s.weekPlans.single.from, DateTime(2026, 12, 26));
    expect(s.weekPlans.single.goals.single.title, 'X');
    // Bir daha çağırmak bir şey değiştirmez.
    reanchorWeeks(s, DateTime.saturday);
    expect(s.sheets.single.start, DateTime(2026, 12, 26));
    expect(addDays(s.sheets.single.start, s.sheets.single.items.firstWhere((x) => x.id == newton.id).day), DateTime(2026, 12, 28));
  });

  test('eski yedek açılınca hafta bir kez cumartesiye taşınır', () {
    final a = makeTestState();
    a.settings.planDay = DateTime.sunday;
    a.settings.weekStartV = 0;
    a.saveSheet(parseSheetText(oba, a, start: DateTime(2026, 12, 28)));
    a.weekPlans.add(WeekPlan(start: DateTime(2026, 12, 27), dailyMinutes: 120, goals: []));
    final b = makeTestState();
    b.importBackup(a.exportBackup());
    expect(b.settings.planDay, DateTime.saturday);
    expect(b.settings.weekStartV, 1);
    expect(b.sheets.single.start, DateTime(2026, 12, 26));
    expect(b.weekPlans.single.start, DateTime(2026, 12, 26));
    // Kullanıcı sonra başka gün seçerse yeniden açılışta zorlanmaz.
    b.setWeekStartDay(DateTime.monday);
    final c = makeTestState();
    c.importBackup(b.exportBackup());
    expect(c.settings.planDay, DateTime.monday);
    expect(c.sheets.single.start, DateTime(2026, 12, 21));
  });

  test('kayıtlar çizelgeyi doldurur, fazlası ekstra', () {
    final s = makeTestState();
    final mon = mondayOf(today());
    final w = parseSheetText(oba, s, start: mon);
    s.saveSheet(w);
    final d0 = mon;
    final newton = w.itemsOn(0)[1];
    // Pazartesi 25 paragraf, Newton 20 soru, hiç olmayan Tarih 30 dk.
    s.addLog(StudyLog(id: newId(), date: d0, subjectId: 'tyt-tur', topicId: null, minutes: 25, questions: 25, note: 'paragraf'));
    s.addLog(StudyLog(id: newId(), date: d0, subjectId: 'ayt-fiz', topicId: newton.topicId, minutes: 40, questions: 20));
    s.addLog(StudyLog(id: newId(), date: d0, subjectId: 'tyt-tar', topicId: null, minutes: 30, questions: 0));
    final r = sheetReport(s, s.sheetFor(mon)!);
    expect(r.items[w.itemsOn(0)[0].id]!.done, isTrue);
    // Newton pazartesi 36, salı 36 hedef: 20 soru pazartesiye gider.
    expect(r.items[newton.id]!.got, 20);
    expect(r.items[newton.id]!.done, isFalse);
    final extraPar = r.extras.where((e) => e.label == 'Paragraf').single;
    expect(extraPar.questions, 5);
    expect(extraPar.inSheet, isTrue);
    expect(r.extras.any((e) => !e.inSheet && e.minutes == 30), isTrue);
    // Elle işaretleme.
    s.toggleSheetItem(w, newton);
    expect(sheetReport(s, w).items[newton.id]!.done, isTrue);
  });

  test('çizelge yedekte ve eşitlemede korunur', () {
    final a = makeTestState();
    final w = parseSheetText(oba, a, start: DateTime(2026, 12, 28));
    a.saveSheet(w);
    final b = makeTestState();
    b.importBackup(a.exportBackup());
    expect(b.sheets.single.items.length, 19);
    final c = makeTestState();
    c.importBackup(jsonEncode(mergeBackups(a.backupJson(), c.backupJson())));
    expect(c.sheets.single.id, w.id);
  });

  test('kronometre: sıfırla geri alınır, bölüm geri alınır', () {
    final s = makeTestState();
    s.swAdjust(600);
    s.swLap();
    expect(s.swLaps.length, 1);
    s.swUndo();
    expect(s.swLaps, isEmpty);
    expect(s.swSeconds, 600);
    s.swReset(undoable: true);
    expect(s.swSeconds, 0);
    s.swUndo();
    expect(s.swSeconds, 600);
    s.swReset();
    expect(s.swCanUndo, isFalse);
  });

  test('kronometre bölümleri: aralık, ad, soru; yedekte kalır', () {
    final s = makeTestState();
    s.swAdjust(420);
    s.swLap();
    s.swAdjust(360);
    s.swLap();
    s.swAdjust(1200);
    expect(s.swSegments, [(0, 420), (420, 780), (780, 1980)]);
    s.swLabel(0, name: 'Paragraf', q: 20);
    s.swLabel(1, name: 'Newton', q: 0);
    final b = makeTestState();
    b.importBackup(s.exportBackup());
    expect(b.swNames, {0: 'Paragraf', 1: 'Newton'});
    expect(b.swQs, {0: 20});
    s.swReset();
    expect(s.swNames, isEmpty);
  });

  test('paragraf kitabı: cümlede anlam paragraf sayılır, bölüm adları konuya gider', () {
    final s = makeTestState();
    final l = StudyLog(id: 'x', date: today(), topicId: 'tyt-tur-0-cumlede-anlam', subjectId: 'tyt-tur', minutes: 20, questions: 20);
    expect(isParagraph(l), isTrue);
    expect(isParagraph(StudyLog(id: 'y', date: today(), topicId: 'tyt-tur-0-yazim-kurallari', minutes: 5)), isFalse);
    expect(matchStudyText(s, 'Diyalog tamamlama').topic?.id, 'tyt-tur-0-paragrafta-yapi-giris-gelisme-sonuc-cuml');
    expect(matchStudyText(s, 'Bir metne bağlı çoklu sorular').topic?.id, 'tyt-tur-0-paragrafta-ana-dusunce-ve-konu');
    expect(matchStudyText(s, 'Cümlede anlam').topic?.id, 'tyt-tur-0-cumlede-anlam');
    expect(s.dailyMinStatus(today()).parQ, 0);
    s.addLog(l);
    expect(s.dailyMinStatus(today()).parQ, 20);
  });
}
