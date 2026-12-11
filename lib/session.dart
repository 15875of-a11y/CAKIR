import 'models.dart';
import 'state.dart';

/// Bir görevin adım adım çalışma oturumu: "nasıl yapacağım?" sorusunun cevabı.

enum StepKind { warmup, learn, examples, test, review, analyze, summary, rest, exam }

class SessionStep {
  SessionStep(this.kind, this.title, this.minutes, this.how);
  final StepKind kind;
  final String title;
  int minutes;

  /// Ne yapılacağı, madde madde.
  final List<String> how;
}

class SessionFaq {
  const SessionFaq(this.q, this.a);
  final String q;
  final String a;
}

class StudySession {
  StudySession(this.steps, this.faq, this.style);
  final List<SessionStep> steps;
  final List<SessionFaq> faq;

  /// Dersin çalışma biçimi (ekranda kısa açıklama).
  final String style;
  int get total => steps.fold(0, (a, s) => a + s.minutes);
}

/// Ders tipi: işlem ağırlıklı, sözel-bilgi, Türkçe (soru ağırlıklı).
enum SubjectStyle { numeric, verbal, turkish }

SubjectStyle styleOf(String? subjectId) {
  final id = subjectId ?? '';
  if (id == 'tyt-tur') return SubjectStyle.turkish;
  if (RegExp(r'-(mat|fiz|kim|geo)$').hasMatch(id)) return SubjectStyle.numeric;
  return SubjectStyle.verbal;
}

const _styleText = {
  SubjectStyle.numeric: 'İşlem dersi: anlatımı kısa tut, asıl öğrenme çözümlü örnek ve soruda olur.',
  SubjectStyle.verbal: 'Bilgi dersi: kavramları kendi cümlenle şemaya dök, sonra soruyla pekiştir.',
  SubjectStyle.turkish: 'Türkçe: konu anlatımı kısa, kazanç soru çözüp yanlışın nedenini bulmakta.',
};

List<SessionStep> _withBreaks(List<SessionStep> steps) {
  final out = <SessionStep>[];
  var run = 0;
  for (var i = 0; i < steps.length; i++) {
    final s = steps[i];
    final rest = steps.skip(i).fold(0, (a, x) => a + x.minutes);
    if (run >= 30 && run + s.minutes > 50 && rest >= 15 && s.kind != StepKind.rest && out.isNotEmpty && out.last.kind != StepKind.rest) {
      out.add(SessionStep(StepKind.rest, 'Mola', 10, [
        'Telefona değil, pencereye bak; su iç, biraz yürü.',
        'Mola bitince doğrudan sıradaki adıma geç.',
      ]));
      run = 0;
    }
    out.add(s);
    run += s.kind == StepKind.rest ? 0 : s.minutes;
  }
  return out;
}

int _share(int total, double f, {int min = 5}) => (total * f).round().clamp(min, 600);

StudySession buildSession(AppState s, PlanTask t) {
  final topic = t.topicIds.isEmpty ? null : s.curriculum.topicById[t.topicIds.first];
  final style = styleOf(t.subjectId ?? topic?.subject.id);
  final guide = topic == null ? null : s.guideOf(topic.id);
  final status = topic == null ? TopicStatus.none : s.statusOf(topic.id);
  final inSchool = topic != null && s.isSchoolTopic(topic.id);
  final total = t.minutes <= 0 ? 50 : t.minutes;
  final q = t.questions;
  final steps = <SessionStep>[];

  switch (t.kind) {
    case TaskKind.study:
      final fresh = status == TopicStatus.none;
      final warm = 5;
      final learn = style == SubjectStyle.turkish
          ? _share(total, 0.2, min: 10)
          : style == SubjectStyle.numeric
              ? _share(total, fresh ? 0.32 : 0.2, min: 10)
              : _share(total, fresh ? 0.35 : 0.22, min: 10);
      final examples = style == SubjectStyle.numeric ? _share(total, 0.13) : 0;
      final analyze = _share(total, 0.12);
      const summary = 5;
      final test = (total - warm - learn - examples - analyze - summary).clamp(10, 600);

      steps.add(SessionStep(StepKind.warmup, 'Hazırlık ve ön bilgi', warm, [
        'Telefonu sessize al, masada sadece defter, kalem ve kaynak olsun.',
        if (guide != null && guide.prereqs.isNotEmpty) 'Ön bilgi kontrolü: ${guide.prereqs.take(3).join('; ')}.',
        if (guide != null && guide.summary.isNotEmpty) 'Konu ne anlatıyor: ${guide.summary}',
        'Defterin yeni sayfasına konunun adını ve bugünün tarihini yaz.',
      ]));
      steps.add(SessionStep(
        StepKind.learn,
        inSchool
            ? 'Okulda işlendi: notlarını tamamla'
            : style == SubjectStyle.turkish
                ? 'Kısa konu anlatımı'
                : 'Konu anlatımı (video ya da kitap)',
        learn,
        [
          if (inSchool) 'Hoca bu konuyu anlattı; uzun video yerine okul notunu oku, eksik kalan yeri kısa bir videodan tamamla.',
          if (!inSchool && style != SubjectStyle.turkish)
            'Tek bir video ya da kitabın konu anlatımı yeter. Videoyu 1,25× izle; anlamadığın yerde durdurup geri sar.',
          if (style == SubjectStyle.turkish) 'En fazla 15-20 dakikalık tek bir anlatım: kural ve örnekleri gör, uzatma.',
          'Not alırken her şeyi yazma. Sayfayı ikiye böl: solda tanım ve kural, sağda 1 örnek.',
          if (style == SubjectStyle.numeric) 'Formülleri kutu içine al; her formülün yanına ne zaman kullanıldığını yaz.',
          if (style == SubjectStyle.verbal) 'Kavramları ok ve kutularla şemaya dök (neden → sonuç, kişi → eser).',
          if (guide != null && guide.listen.isNotEmpty) 'Dikkat et: ${guide.listen.take(2).join('; ')}.',
        ],
      ));
      if (examples > 0) {
        steps.add(SessionStep(StepKind.examples, 'Çözümlü örnekler', examples, [
          'Kitaptaki çözümlü örneklerin çözümünü kapat, önce kendin dene.',
          'Takıldığın yerde çözüme bak ve o adımı defterine "püf" diye not et.',
          'Her örnek tipinden en az birini kendi başına çöz.',
        ]));
      }
      steps.add(SessionStep(StepKind.test, q > 0 ? '$q soru test' : 'Soru çözümü', test, [
        'Hepsini bitir; referans soru başına ~${style == SubjectStyle.numeric ? '1,5' : '1'} dk. Çözdükçe aşağıdan +1 bas.',
        'Kolaydan zora: önce başlangıç seviyesi bir test, kalan sürede orta seviye.',
        'Emin olmadığın soruyu işaretle, 2 dakikadan fazla takılma, geç.',
        'Cevap anahtarına test bitince bak; arada bakma.',
      ]));
      steps.add(SessionStep(StepKind.analyze, 'Yanlış ve boş analizi', analyze, [
        'Her yanlış için nedenini yaz: bilgi eksiği mi, işlem hatası mı, dikkat mi?',
        'Bilgi eksiği olanların kuralını not sayfana ekle.',
        'Hâlâ çözemediğin soruların fotoğrafını çek; dershanede boş hocaya ya da okulda hocana sor.',
        if (guide != null && guide.pitfalls.isNotEmpty) 'Bu konunun tuzakları: ${guide.pitfalls.take(2).join('; ')}.',
      ]));
      steps.add(SessionStep(StepKind.summary, 'Özet ve kapanış', summary, [
        'Konuyu 3-4 satırda kendi cümlenle yaz; bu, tekrar günlerinde okuyacağın özet.',
        'ÇAKIR\'da görevi tamamla; çözdüğün soru, doğru ve yanlış sayısını gir.',
        if (topic != null) 'Konuyu bitirdiysen "Konu bitti" de; 1-3-7-21-45 günlük tekrarlar planlanır.',
      ]));
    case TaskKind.review:
      final read = _share(total, 0.3, min: 5);
      final analyze = _share(total, 0.2, min: 5);
      steps.add(SessionStep(StepKind.review, 'Özetini oku, ezberden yaz', read, [
        'Önce defteri kapalıyken konudan hatırladıklarını boş kâğıda yaz.',
        'Sonra özetine ve not sayfana bakıp eksiklerini kırmızı kalemle ekle.',
        'Geçen sefer yanlış yaptığın soruları yeniden çöz.',
      ]));
      steps.add(SessionStep(StepKind.test, q > 0 ? '$q karma soru' : 'Karma soru', (total - read - analyze).clamp(10, 600), [
        'Farklı zorlukta, karışık sorular: çıkmış ya da deneme tipi tercih et.',
        'Süre tut; bu sefer hız da önemli.',
      ]));
      steps.add(SessionStep(StepKind.analyze, 'Yanlış analizi', analyze, [
        'Yanlışların aynı yerdeyse o kuralı özetine ekle.',
        'Tekrarı tamamla; sonraki tekrar tarihi otomatik ilerler.',
      ]));
    case TaskKind.mixed:
      steps.add(SessionStep(StepKind.test, q > 0 ? '$q karışık soru' : 'Karma test', (total * 0.75).round(), [
        'Son konuları karışık sırayla çöz: hangi konunun sorusu olduğunu kendin tanımalısın.',
        'Gerçek sınav gibi süre tut, cevapları en sonda kontrol et.',
      ]));
      steps.add(SessionStep(StepKind.analyze, 'Hangi konu zayıf?', (total * 0.25).round().clamp(5, 60), [
        'Yanlışları konulara göre say; en çok yanlış olan konu bir sonraki tekrarın.',
      ]));
    case TaskKind.exam:
      steps.add(SessionStep(StepKind.exam, 'Deneme', total, [
        'Sınav saatinde, sessiz bir yerde, tek oturumda çöz. Telefon başka odada.',
        'Optik form kullan, süreyi kendin değil saat tutsun.',
        'Bitince netlerini Denemeler sekmesine gir, sonuç metni ya da PDF varsa yapay zekâya at.',
      ]));
    case TaskKind.custom:
      steps.add(SessionStep(StepKind.test, t.title, total, [
        if (t.subtitle.isNotEmpty) t.subtitle,
        'Başlamadan önce bitince ne elinde olacak, tek cümleyle yaz.',
        'İşi bitirmeye odaklan; yorulunca 5-10 dakika mola ver, kronometreyi durdur.',
      ]));
  }

  final faq = <SessionFaq>[
    SessionFaq(
      'Video mu izleyeyim, kitaptan mı çalışayım?',
      inSchool
          ? 'Okulda işlendiyse önce kendi notun. Video sadece anlamadığın kısım için, tamamını izleme.'
          : style == SubjectStyle.turkish
              ? 'Türkçe konuları için kısa bir anlatım yeter; çoğu zamanı soruya ayır.'
              : 'Konuyu ilk kez görüyorsan tek bir video (1,25×) ya da kitabın konu anlatımı. İkisini birden yapma; zaman kaybı.',
    ),
    const SessionFaq(
      'Video izlerken not alayım mı?',
      'Evet ama kısa: tanım, kural/formül ve bir örnek. Videoyu durdurarak yaz; izlerken aynı anda yazmaya çalışma. '
          'Her şeyi yazarsan tekrar ederken okumazsın.',
    ),
    const SessionFaq(
      'Süre mi tutayım, işi mi bitireyim?',
      'İşi bitir, süre sadece ölçülür. Kronometre ileri sayar: adımı bitirince "Bu adım bitti"ye bas. '
          'Yanındaki aralık sana ne kadar iyi gittiğini söyler (çok iyi / ideal / uzun ama olur). '
          'Uzun sürdüyse sorun değil; uygulama senin hızını öğrenir ve sonraki planları ona göre gerçekçi kurar.',
    ),
    const SessionFaq(
      'Mola ne zaman?',
      '45-50 dakika kesintisiz çalıştıysan 10 dakika mola ver; plan uzun oturumlara molayı kendisi ekler. '
          'Kronometreyi durdurursan mola süren çalışma süresine sayılmaz.',
    ),
    const SessionFaq(
      'Test mi çözeyim önce?',
      'Yeni konuda önce anlatım, sonra soru. Konuyu biliyorsan (okulda işlendiyse, tekrar ediyorsan) '
          'doğrudan test çöz, yanlışlarına göre anlatıma dön.',
    ),
    const SessionFaq(
      'Takılırsam ne yapayım?',
      '2 dakikadan fazla uğraşma, işaretle ve geç. Test bitince çözüme bak; anlamazsan fotoğrafını çek, '
          'dershane kütüphanesinde boş hocaya sor.',
    ),
    if (q > 0)
      SessionFaq(
        '$q soru çok mu, az mı?',
        'Yeni konu için 40-60 soru iyi bir başlangıç. Soru sayısını görev kartından değiştirebilirsin; '
            'çözdüğün her soru haftalık sayacına eklenir.',
      ),
  ];

  return StudySession(_withBreaks(steps), faq, _styleText[style]!);
}
