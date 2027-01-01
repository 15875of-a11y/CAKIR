import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cakir/lifetime.dart';
import 'package:cakir/mistakes.dart';
import 'package:cakir/models.dart';
import 'package:cakir/pdf/facts.dart';
import 'package:cakir/pdf/kit.dart' show Kit;
import 'package:cakir/pdf/story.dart';
import 'package:cakir/pdf/tr_ek.dart';
import 'package:cakir/rank_sim.dart';
import 'package:cakir/report_pdf.dart';
import 'package:cakir/state.dart';
import 'package:cakir/util.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;
import 'lifetime_test.dart' show fillDemo;

ReportFonts _fonts() {
  ByteData font(String w) => ByteData.sublistView(File('assets/fonts/$w.ttf').readAsBytesSync());
  return ReportFonts(font('Jakarta-400'), font('Jakarta-700'), font('Jakarta-800'), hand: font('PatrickHand-400'), script: font('Caveat-700'));
}

final _now = DateTime(2027, 1, 1, 21, 30);

AppState _state(int days, {bool rich = true, bool exams = true, String name = 'Deniz'}) {
  TopicWeights.instance ??= TopicWeights.parse(File('assets/topic_weights.json').readAsStringSync());
  final s = makeTestState();
  s.settings.name = name;
  if (days > 0) fillDemo(s, dayOf(_now), days);
  if (!exams) s.mockExams.clear();
  if (!rich) return s;
  s.settings.goal = Goal(type: 'SAY', rank: 15000, program: 'Bilgisayar Mühendisliği', university: 'İTÜ');
  final rnd = math.Random(3);
  for (final t in s.curriculum.topicById.values.toList()) {
    final m = s.statsOf(t.id).minutes;
    if (m > 0) s.setStatus(t.id, m > 150 && rnd.nextDouble() < .5 ? TopicStatus.done : TopicStatus.studying);
  }
  for (final x in buildMistakes(s, now: _now).items) {
    if (rnd.nextDouble() < .35) s.reviews[x.id] = WrongReview(done: x.todo, why: {'bilgi': x.todo}, at: x.date.add(const Duration(days: 1)));
  }
  return s;
}

/// Defteri üretir; yerleşim denetimini, yazılan metinleri ve ham PDF'i döndürür.
Future<({List<String> audit, List<String> said, String raw, int pages})> _make(AppState s) async {
  Kit.audit = [];
  Kit.said = [];
  var n = 0;
  try {
    final bytes = await lifetimeReportPdf(s, _fonts(), now: _now, onPages: (x) => n = x);
    return (audit: Kit.audit!, said: Kit.said!, raw: latin1.decode(bytes), pages: n);
  } finally {
    Kit.audit = null;
    Kit.said = null;
  }
}

/// Cümlelerde kalmaması gerekenler: çözülmemiş işaret, boş değer, çift boşluk, yanlış boşluklu noktalama.
final _bad = RegExp(r'==|!!|\+\+|\*\*|~~|\{\{|\}\}|\[\[|\]\]|\bnull\b|NaN|Infinity|Instance of|  |\$\{| ,| \.(?!\d)|\.\.');

/// Kenar sekmeleri: "3  Soru".
final _tab = RegExp(r'^\d+  \S+$');

void main() {
  final cases = <String, AppState Function()>{
    '110 gün': () => _state(110),
    '1 gün': () => _state(1),
    '3 gün': () => _state(3),
    '20 gün': () => _state(20),
    '55 gün': () => _state(55),
    '400 gün': () => _state(400),
    'hedefsiz, durumsuz': () => _state(110, rich: false),
    'denemesiz': () => _state(60, exams: false),
    'adsız': () => _state(30, name: ''),
    'kayıtsız': () => _state(0, rich: false),
  };
  for (final c in cases.entries) {
    test('defter (${c.key}): taşma, boş sayfa, bozuk cümle ve kırık bağlantı yok', () async {
      final r = await _make(c.value());
      expect(r.audit, isEmpty, reason: 'yerleşim denetimi');
      final bad = {
        for (final t in r.said)
          if (!_tab.hasMatch(t) && _bad.hasMatch(t.replaceAll('\u00A0', ' '))) t,
      };
      expect(bad, isEmpty, reason: 'bozuk metin');
      expect(RegExp(r'/Type/Page\b(?!s)').allMatches(r.raw).length, r.pages);
      // İçindekiler ve sekmeler: her bağlantının hedefi defterde var.
      final names = {for (final m in RegExp(r'\(([a-zA-Z0-9-]+)\)<</D\[').allMatches(r.raw)) m[1]!};
      final used = {for (final m in RegExp(r'/S/GoTo/D\(([^)]+)\)').allMatches(r.raw)) m[1]!};
      expect(used.difference(names), isEmpty, reason: 'hedefi olmayan bağlantı');
      if (c.key == 'kayıtsız') {
        expect(r.pages, 1);
      } else {
        expect(names, containsAll(['harita', 'bakis', 'zaman', 'soru', 'ders', 'konu', 'plan', 'gelisim', 'ek']));
        expect(RegExp(r'/Title\(').allMatches(r.raw).length + RegExp(r'/Title<').allMatches(r.raw).length, greaterThan(10), reason: 'yer imleri');
      }
    });
  }

  test('defterdeki ana sayılar kayıtlarla aynı', () async {
    final s = _state(110);
    final r = buildLifetime(s, now: _now);
    final said = (await _make(s)).said.join('\n').replaceAll('\u00A0', ' ');
    expect(said, contains(fmtInt(r.total.questions)));
    expect(said, contains('${r.activeDays} / ${r.spanDays}'));
    expect(said, contains('%${(r.total.acc! * 100).round()}'));
    expect(said, contains('Selam Deniz,'));
    // Her dersin adı ve süresi geçer.
    for (final x in r.subjects) {
      expect(said, contains(x.name));
    }
    final m = buildMistakes(s, now: _now);
    expect(said, contains('${m.left}'));
  });

  test('7 günlük taslak: bir konu en çok iki kez ve en az üç gün arayla', () {
    for (final days in [1, 3, 20, 110, 400]) {
      final plan = Facts(_state(days), _now).draft();
      expect(plan.length, 7);
      expect(plan.first.date, DateTime(2027, 1, 2));
      final at = <String, List<int>>{};
      for (var i = 0; i < 7; i++) {
        expect(plan[i].tasks, isNotEmpty);
        expect({for (final t in plan[i].tasks) '${t.title}|${t.detail}'}.length, plan[i].tasks.length, reason: 'aynı gün aynı iş iki kez');
        for (final t in plan[i].tasks) {
          if (t.detail.contains('yanlış') && !t.detail.contains('20 soru') || t.detail.contains('tozunu al') || t.detail.contains('süre tutarak')) continue;
          (at['${t.title}|${t.subjectId}'] ??= []).add(i);
        }
      }
      for (final e in at.entries) {
        expect(e.value.length, lessThanOrEqualTo(2), reason: '$days gün: ${e.key}');
        if (e.value.length == 2) expect(e.value[1] - e.value[0], greaterThanOrEqualTo(3), reason: '$days gün: ${e.key}');
      }
    }
  });

  test('ruh hâli ve verim puanı doğru etikete yazılır', () {
    final s = makeTestState();
    // Uygulama ruh hâlini 1–5, verimi 1–4 olarak saklar.
    s.addLog(StudyLog(id: 'h', date: DateTime(2026, 12, 30, 18), subjectId: 'tyt-mat', minutes: 60, mood: 5, rating: 4));
    s.addLog(StudyLog(id: 'k', date: DateTime(2026, 12, 31, 18), subjectId: 'tyt-mat', minutes: 30, mood: 1, rating: 1));
    final r = buildLifetime(s, now: _now);
    expect(r.byMood[4]?.minutes, 60);
    expect(r.byMood[0]?.minutes, 30);
    expect([for (var i = 0; i < 4; i++) r.ratingCount[i] ?? 0], [1, 0, 0, 1]);
  });

  test('ekler sayının okunuşuna uyar', () {
    expect(nEk(81, Ek.sinde), "81'inde");
    expect(nEk(6, Ek.si), "6'sı");
    expect(nEk(3, Ek.den), "3'ten");
    expect(nEk(40, Ek.e), "40'a");
    expect(nEk(100, Ek.i), "100'ü");
    expect(nEk(9, Ek.sinde), "9'unda");
    expect(pEk(.64, Ek.i), "%64'ü");
    expect(pEk(.70, Ek.e), "%70'e");
    expect(wEk('Kimya', Ek.e), "Kimya'ya");
    expect(wEk('Fizik', Ek.de), "Fizik'te");
    expect(wEk('Deniz', Ek.nin), "Deniz'in");
  });

  test('aynı adlı konular ünitesiyle ayrılır', () {
    final s = _state(400);
    final f = Facts(s, _now);
    final seen = <String>{};
    for (final t in f.r.topics) {
      final topic = s.curriculum.topicById[t.id];
      if (topic == null) continue;
      expect(seen.add('${topic.subject.id}|${f.label(t)}'), isTrue, reason: 'çift ad: ${f.label(t)}');
    }
    expect(Story(f).letter(), isNotEmpty);
  });
}
