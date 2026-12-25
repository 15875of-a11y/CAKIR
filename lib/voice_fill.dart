// Kronometre kaydı için sesle doldurma: söylenen metinden ders, konu, süre, soru/doğru/yanlış,
// bölüm türü, his ve değerlendirme çıkarılır. Sayı ve konu tanıma dikte ayrıştırıcısından gelir.
import 'dictation.dart';
import 'state.dart';
import 'util.dart';

class VoiceFill {
  String? topicId, subjectId, kind, place;
  int? minutes, questions, correct, wrong, mood, rating;
  String note = '';

  bool get any => topicId != null || subjectId != null || minutes != null || questions != null || mood != null || rating != null || kind != null;

  /// Doldurulan alanların kısa listesi (kullanıcıya gösterilir).
  List<String> filled(AppState s) => [
        if (topicId != null) 'konu: ${s.curriculum.topicById[topicId]?.name ?? topicId}'
        else if (subjectId != null) 'ders: ${s.curriculum.subjectById[subjectId]?.name ?? subjectId}',
        if (minutes != null) 'süre: $minutes dk',
        if (questions != null) 'soru: $questions',
        if (correct != null) 'doğru: $correct',
        if (wrong != null) 'yanlış: $wrong',
        if (place != null) 'yer',
        if (kind != null) 'tür',
        if (mood != null) 'his',
        if (rating != null) 'değerlendirme',
      ];
}

VoiceFill parseVoiceFill(String text, AppState s, {DateTime? now}) {
  final v = VoiceFill()..note = text.trim();
  final r = parseDictation(text, s, now: now);
  final e = r.entries.where((x) => !x.plan && x.hasTarget).firstOrNull ?? r.entries.where((x) => !x.plan).firstOrNull;
  if (e != null) {
    v.topicId = e.topicId;
    v.subjectId = e.subjectId ?? (e.topicId == null ? null : s.curriculum.topicById[e.topicId]?.unit.subject.id);
    // Kronometre süreyi zaten ölçtü: ders sayısından tahmin edilen süreyle ezme.
    if (e.minutes > 0 && !e.minutesEstimated) v.minutes = e.minutes;
    if (e.place.isNotEmpty) v.place = e.place;
    if (e.questions > 0 && !e.questionsEstimated) v.questions = e.questions;
    if (e.correct > 0) v.correct = e.correct;
    if (e.wrong > 0) v.wrong = e.wrong;
  }
  if (v.minutes == null && r.sessionMinutes != null) v.minutes = r.sessionMinutes;
  final f = digitize(fold(text));
  // Doğru/yanlış söylenip toplam söylenmediyse soru = doğru + yanlış (+ boş).
  final blank = RegExp(r'(\d+)\s*(?:tane\s*)?bos').firstMatch(f);
  if (v.questions == null && (v.correct != null || v.wrong != null)) {
    v.questions = (v.correct ?? 0) + (v.wrong ?? 0) + (int.tryParse(blank?.group(1) ?? '') ?? 0);
  }

  // Bölüm türü
  if (RegExp(r'video\w*\s+(?:uzerinden|ustunden|den|dan)?\s*\w*\s*soru|videodan soru|videodaki soru').hasMatch(f)) {
    v.kind = 'vsoru';
  } else if (RegExp(r'\bvideo\w*\b.*\b(?:izledim|izle|bitirdim)|\bkonu anlatim\w*').hasMatch(f) && v.questions == null) {
    v.kind = 'video';
  } else if (RegExp(r'\b(?:kitab\w*|kitap\w*|pdf\w*|test kitab\w*|kaynag\w*|fasikul\w*)').hasMatch(f)) {
    v.kind = 'kitap';
  }

  // His (1–5)
  if (RegExp(r'\b(?:berbat|cok kotu|bitkin|cok yorgun|tukendim)').hasMatch(f)) {
    v.mood = 1;
  } else if (RegExp(r'\b(?:yorgun\w*|sikildim|kotu\w*|moralim bozuk|uykum)').hasMatch(f)) {
    v.mood = 2;
  } else if (RegExp(r'\b(?:harika|super|mukemmel|cok iyi hissed\w*|enerjik|gaz\w*)').hasMatch(f)) {
    v.mood = 5;
  } else if (RegExp(r'\b(?:iyi hissed\w*|keyfim yerinde|guzel gecti|iyiyim|mutlu\w*)').hasMatch(f)) {
    v.mood = 4;
  } else if (RegExp(r'\b(?:normal|fena degil|idare eder hissed\w*)').hasMatch(f)) {
    v.mood = 3;
  }

  // Değerlendirme (1–4)
  if (RegExp(r'\b(?:bosa gecti|verimsiz|hic verim\w*|odaklanamadim)').hasMatch(f)) {
    v.rating = 1;
  } else if (RegExp(r'\bcok verimli|\bsuper verimli|\bful odak').hasMatch(f)) {
    v.rating = 4;
  } else if (RegExp(r'\bverimli|\biyi degerlendir\w*|\bodaklandim').hasMatch(f)) {
    v.rating = 3;
  } else if (RegExp(r'\bidare eder|\bfena degil\w*\s*verim|\bso so').hasMatch(f)) {
    v.rating = 2;
  }
  return v;
}
