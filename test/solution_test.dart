import 'dart:io';

import 'package:cakir/solution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemini çözümü sorulara ayrılır', () {
    const t = '''**SORU 1**
KONU: TYT Geometri • Dörtgenler
CEVAP: C) 22
ADIM: [AC] ⊥ [BD] | Köşegenler birbirine dik.
ADIM: x² + y² = 5² + 6² = 61 | Karşılıklı kenarların kareleri toplamı eşit: iks kare artı ye kare, altmış bir.
ADIM: |AB|² = 36 | abe kare otuz altı.
KURAL: Köşegenleri dik dörtgende karşılıklı kenarların kareleri toplamı eşittir.

SORU 2
CEVAP: B
1. ADIM: Pisagor | Pisagor yazalım.
''';
    final m = parseSolutions(t);
    expect(m.keys, [1, 2]);
    expect(m[1]!.answer, 'C');
    expect(m[1]!.topic, contains('Dörtgen'));
    expect(m[1]!.steps.length, 3);
    expect(m[1]!.steps[1].screen, 'x² + y² = 5² + 6² = 61');
    expect(m[1]!.steps[2].screen, '|AB|² = 36');
    expect(m[1]!.steps[2].say, 'abe kare otuz altı.');
    expect(m[1]!.rule, contains('Köşegenleri'));
    expect(m[2]!.steps.single.say, 'Pisagor yazalım.');
  });

  test('sesli metin doğal Türkçe olur', () {
    expect(speakable('|AB|² = 36'), 'abe kare eşittir 36');
    expect(speakable('ABC üçgeninde BD kenarortay'), 'abece üçgeninde bede kenarortay');
    expect(speakable('x + y = 11'), 'iks artı ye eşittir 11');
    expect(speakable('√121 = 11'), 'karekök 121 eşittir 11');
    expect(speakable('TYT sorusu'), 'TYT sorusu');
    expect(speakable('Sonuç 12 .'), 'Sonuç 12.');
    expect(speakable('m(B) = 90°'), 'm(be) eşittir 90 derece');
    final n = narration(parseSolutions('SORU 3\nCEVAP: D\nADIM: a | Bir.\nKURAL: Kısa.')[3]!, 3);
    expect(n.first, startsWith('3. soru'));
    expect(n, contains('Doğru cevap: de seçeneği.'));
  });

  test('istem soru sayısını ve biçimi içerir', () {
    final p = solvePrompt(12);
    expect(p, contains('12 soru'));
    expect(p, contains('ADIM:'));
    expect(solvePrompt(1, only: 7), contains('SORU 7'));
  });

  test('video senaryosu ayrıştırılır ve sahneye çevrilir', () {
    final f = File('test/fixtures/video_script.txt');
    final v = parseVideoScript(f.readAsStringSync())!;
    expect(v.topic, contains('Dörtgen'));
    expect(v.steps.length, 5);
    expect(v.letter, 'B');
    expect(v.value, '12');
    expect(v.figure!['points'], hasLength(5));
    expect((v.figure!['segments'] as List).length, 6);
    expect((v.figure!['labels'] as List).first, {'a': 'A', 'b': 'B', 'text': '5'});
    expect(v.steps.first.color, 'blue');
    expect(v.steps.first.hl, [['A', 'C'], ['B', 'D']]);
    final sc = v.toScene(8);
    expect(sc['question']['say'], startsWith('8. soru'));
    expect(sc['answer']['say'], 'Doğru cevap: be seçeneği, 12.');
    expect((sc['steps'] as List)[1]['write'], '|AB|² + |CD|² = |BC|² + |AD|²');
    expect(sc['rule']['say'], startsWith('Aklında kalsın: '));
    // bozuk / eksik girdiler
    expect(parseVideoScript('merhaba'), isNull);
    expect(parseVideoScript('{"adimlar": []}'), isNull);
    final m = parseVideoScript('{"konu":"x","adimlar":[{"ses":"Bir.","yazi":"1",},],"cevap":"C) 4","sekil":null}')!;
    expect(m.letter, 'C');
    expect(m.figure, isNull);
    expect(m.toScene(1)['figure'], isNull);
  });

  test('video istemi biçimi anlatır', () {
    expect(videoPrompt(), contains('"adimlar"'));
    expect(videoPrompt(forPaste: true), contains('```json'));
  });
}
