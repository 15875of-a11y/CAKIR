import 'dart:convert';
import 'dart:io';

import 'package:cakir/models.dart';
import 'package:cakir/projections.dart';
import 'package:cakir/rank_sim.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  final tw = TopicWeights.parse(File('assets/topic_weights.json').readAsStringSync());
  final cur = jsonDecode(File('assets/curriculum.json').readAsStringSync()) as Map<String, dynamic>;

  test('müfredattaki her konunun çıkmış soru kaydı var', () {
    for (final ex in cur['exams'] as List) {
      for (final sb in ex['subjects'] as List) {
        for (final u in sb['units'] as List) {
          for (final t in u['topics'] as List) {
            expect(tw.topics.containsKey(t['id']), isTrue, reason: t['id'] as String);
          }
        }
      }
    }
  });

  test('Newton yasaları: 2018–2026 AYT verisi', () {
    final f = tw.freqOf('ayt-fiz-11-newton-hareket-yasalari')!;
    expect(f.perExam, closeTo(.89, .01));
    expect(f.hits, 7); // 2026–2018: 1,1,0,1,1,0,2,1,1
    expect(f.dep, greaterThan(4));
    expect(f.years!.length, 9);
  });

  test('Maarif ile yeni konu: soru yok, işaretli', () {
    final f = tw.freqOf('tyt-mat-10-bayes-teoremi')!;
    expect(f.perExam, 0);
    expect(f.kind, 'new');
  });

  test('saat bütçesi toplamları kalan güne eşit', () {
    final s = makeTestState();
    TopicWeights.instance = tw;
    final b = studyBudget(s);
    final sumMin = b.subjects.fold(0.0, (a, x) => a + x.minH);
    final sumMax = b.subjects.fold(0.0, (a, x) => a + x.maxH);
    expect(sumMin, closeTo(b.minTotal, 1e-6));
    expect(sumMax, closeTo(b.maxTotal, 1e-6));
    for (final sb in b.subjects) {
      for (final t in sb.items) {
        expect(t.konuMin + t.testMin, closeTo(t.minH, 1e-9));
        expect(t.note, isNotEmpty);
      }
    }
    // başlanmamış ve çok soru gelen konu, az soru gelen konudan fazla saat alır
    final par = b.byTopic['tyt-tur-0-paragrafta-yardimci-dusunce']!;
    final cati = b.byTopic.values.firstWhere((t) => t.name == 'Fiilde Çatı');
    expect(par.maxH, greaterThan(cati.maxH * 10));
    expect(par.status, TopicStatus.none);
    TopicWeights.instance = null;
  });
}
