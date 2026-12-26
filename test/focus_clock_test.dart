import 'dart:convert';

import 'package:cakir/sync_merge.dart';
import 'package:cakir/util.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_test.dart' show makeTestState;

void main() {
  test('Bitir: sıfırlanan kronometre diğer cihazın eski kaydından geri gelmez', () {
    final a = makeTestState();
    a.swToggle(); // başlat
    a.swAdjust(25 * 60);
    final remote = jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>; // bulutta: çalışan kronometre
    expect(remote['sw'], isNotNull);
    a.swReset(); // Bitir → kaydet
    final local = jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;
    // Bulut daha sonra kaydedilmiş olsa bile
    remote['savedAt'] = DateTime.now().add(const Duration(minutes: 1)).toIso8601String();
    for (final m in [mergeBackups(local, remote), mergeBackups(remote, local)]) {
      expect(m['sw'], isNull);
      final b = makeTestState()..importBackup(jsonEncode(m));
      expect(b.swActive, isFalse);
    }
  });

  test('kronometre: diğer cihazda yeni başlatılan süre korunur', () {
    final a = makeTestState();
    final old = jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;
    a.swToggle();
    final now = jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>;
    old['savedAt'] = DateTime.now().add(const Duration(minutes: 1)).toIso8601String();
    expect(mergeBackups(old, now)['sw'], isNotNull);
  });

  test('günlük hedef: bugüne özel ve haftalık', () {
    final s = makeTestState();
    s.setWeekTarget(180);
    expect(s.targetFor(today()), 180);
    expect(s.hourTargets.target, 180);
    s.setDayTarget(today(), 150);
    expect(s.targetFor(today()), 150);
    expect(s.targetFor(addDays(today(), 1)), 180);
    expect(s.hourTargets.target, 150);
    final b = makeTestState()..importBackup(jsonEncode(s.toJson()));
    expect(b.targetFor(today()), 150);
    s.setDayTarget(today(), null);
    expect(s.targetFor(today()), 180);
  });
}
