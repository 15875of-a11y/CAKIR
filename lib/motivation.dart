import 'dart:math';

import 'backlog.dart';
import 'state.dart';
import 'util.dart';

/// Hiç tekrar etmeyen motivasyon cümleleri.
///
/// Üç kaynak karıştırılır:
///  1. Senin verinle kurulan cümleler (kalan gün, bugünkü soru, seri, biriken iş…)
///     — sayılar her gün değiştiği için kendiliğinden yenilenir.
///  2. Hazır cümleler.
///  3. Parçalardan kurulan cümleler (açılış × öz × kapanış: on binlerce farklı cümle).
/// Gösterilen her cümlenin özeti cihazda saklanır; aynısı bir daha seçilmez.
class Motivator {
  Motivator(this.s, [Random? rnd]) : _rnd = rnd ?? Random();
  final AppState s;
  final Random _rnd;

  String next() {
    for (var i = 0; i < 400; i++) {
      final text = _candidate();
      final h = hashOf(text);
      if (!s.motivationSeen.contains(h)) {
        s.markMotivationSeen(h);
        return text;
      }
    }
    // Neredeyse her şey gösterildiyse: en eski kayıtları unut.
    s.motivationSeen.clear();
    final text = _composed();
    s.markMotivationSeen(hashOf(text));
    return text;
  }

  /// Çalıştırmalar arasında aynı kalan özet (FNV-1a).
  static int hashOf(String text) {
    var h = 0x811c9dc5;
    for (final c in text.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h;
  }

  String _candidate() {
    final r = _rnd.nextDouble();
    if (r < 0.3) {
      final d = _dataLines();
      if (d.isNotEmpty) return d[_rnd.nextInt(d.length)];
    }
    if (r < 0.55) return _ready[_rnd.nextInt(_ready.length)];
    return _composed();
  }

  String _composed() {
    final name = s.settings.name.trim().split(' ').first;
    var open = _openers[_rnd.nextInt(_openers.length)];
    if (open.contains('{ad}')) open = name.isEmpty ? '' : open.replaceAll('{ad}', name);
    final core = _cores[_rnd.nextInt(_cores.length)];
    final close = _closers[_rnd.nextInt(_closers.length)];
    final body = open.isEmpty ? core : '$open${_lowerFirst(core)}';
    return close.isEmpty ? body : '$body $close';
  }

  List<String> _dataLines() {
    final t0 = today();
    final left = daysBetween(t0, s.settings.examDate);
    final weeks = (left / 7).floor();
    final todayQ = s.totalsBetween(t0, t0).questions;
    final todayM = s.totalsBetween(t0, t0).minutes;
    final streak = s.streak;
    final b = backlogOf(s);
    var done = 0, total = 0;
    for (final t in s.curriculum.topicById.values) {
      total++;
      if (s.progress[t.id]?.status.index == 2) done++;
    }
    final out = <String>[
      if (left > 0) 'YKS\'ye $left gün var. Bugün o günlerden sadece biri — ama senin elinde olan tek gün bu.',
      if (weeks > 0) '$weeks hafta. Her hafta bir tema bitirsen bile fazlasıyla yeter.',
      if (left > 0) '$left gün sonra bugünkü seninle gurur duyacak biri var: sen.',
      if (todayQ > 0) 'Bugün $todayQ soru çözdün. ${todayQ >= 100 ? 'Bu tempo derece temposu.' : 'Bir test daha ekle, günü kapat.'}',
      if (todayQ == 0) 'Bugün henüz soru yok. İlk 10 soruyu çöz, gerisi kendiliğinden gelir.',
      if (todayM >= 60) 'Bugün ${fmtMinutes(todayM)} çalıştın. Beynin şu an yeni bağlantılar kuruyor.',
      if (streak >= 2) '$streak gündür aralıksız çalışıyorsun. Zinciri bugün kırma.',
      if (streak >= 7) '$streak günlük seri! Bu artık alışkanlık, irade değil.',
      if (b.missed.isNotEmpty)
        '${b.missed.length} görev birikti ama panik yok: ${b.suggestedDays()} güne bölersen günde sadece ~${(b.missedMinutes / b.suggestedDays()).round()} dk.',
      if (b.missed.isEmpty && b.todayLeft.isEmpty && s.tasksOn(t0).isNotEmpty)
        'Bugünün planı bitti, birikmiş iş de yok. Hak ettin, biraz nefes al.',
      if (b.todayLeft.isNotEmpty)
        'Bugün ${b.todayLeft.length} görev kaldı (${fmtMinutes(b.todayMinutes)}). En kısasıyla başla.',
      if (b.reviews.isNotEmpty) '${b.reviews.length} konu tekrar bekliyor. 15 dakikalık bir bakış unutmayı sıfırlar.',
      if (total > 0 && done > 0) 'Konu ağacının %${(done * 100 / total).round()}\'i bitti. Her işaret, sınavda bir soru demek.',
      if (total > 0 && done == 0) 'Konu ağacında ilk konuyu bitirdiğinde o yüzde artık hiç sıfıra dönmeyecek.',
    ];
    return out;
  }
}

String _lowerFirst(String s) {
  final c = s[0];
  final l = c == 'İ' ? 'i' : c == 'I' ? 'ı' : c.toLowerCase();
  return '$l${s.substring(1)}';
}

const _ready = <String>[
  'Bugün attığın küçük adım, yarın koşabileceğin yolun ilk taşı.',
  'Zor soru seni durdurmak için değil, sınırını göstermek için orada.',
  'Yanlış yaptığın her soru, sınavda doğru yapacağın bir soru oldu.',
  'Kimse seni senin kadar çalıştıramaz. Kimse de senin yerine kazanamaz.',
  'Odaklandığın 25 dakika, dağıldığın 3 saatten değerlidir.',
  'Telefon bekleyebilir. Hedeflerin beklemez.',
  'Mükemmel gün yok; yapılmış gün var.',
  'Bir test daha. Sadece bir tane. Sonra karar ver.',
  'Yorulduysan dinlen, ama vazgeçme.',
  'Sınav salonunda hatırlayacağın şey, bugün tekrar ettiğin şey olacak.',
  'Bildiğin konuyu tekrar etmek sıkıcı gelebilir; netini yükselten de o tekrar.',
  'Hedefin yüksekse merdivenin basamakları küçük olabilir. Yeter ki çık.',
  'Bugün çalışırsan, sınav günü sadece hatırlarsın.',
  'Yavaş ilerlemek, hiç ilerlememekten kat kat iyidir.',
  'Disiplin, motivasyonun bittiği yerde devreye girer.',
  'Bir soruyu anlamak, on soruyu ezberlemekten güçlüdür.',
  'Dünkü sen ile yarış, başkasıyla değil.',
  'Her deneme bir provadır; asıl gösteri haziranda.',
  'Netin düştüyse moralin düşmesin. Analiz et, düzelt, devam et.',
  'Masaya oturmak işin yarısı. Gerisi zaten geliyor.',
  'Kafan karıştıysa doğru yoldasın; öğrenme tam orada başlar.',
  'Bugün zorlandığın konu, birkaç hafta sonra en sevdiğin konu olabilir.',
  'Sabır, en uzun soruyu bile çözer.',
  'Planına güven. Bir gün kötü geçerse plan seni toparlar.',
  'Bir saatlik odak, bir günlük yarım yamalak çalışmadan iyidir.',
  'Kendine nazik ol ama işine sert.',
  'Hedefini yaz, her gün bak. Gözünün önündeki şey eline geçer.',
  'Çözemediğin soruya ertesi gün tekrar bak; çoğu zaman cevap uykuda gelir.',
  'Fizik formülü değil, düşünme biçimi. Biraz sabret, oturur.',
  'Matematikte hız, doğrulukla gelir. Önce doğru, sonra hızlı.',
  'Paragraf her gün, bir gün bile atlamadan. Türkçe neti oradan gelir.',
  'Kimyada denge gibi: girdi kadar çıktı. Çalıştığın kadar net.',
  'Biyolojide her sistem bir hikâye. Hikâyeyi anlatabiliyorsan biliyorsun.',
  'Tarih ezber değil; neden-sonuç zinciri. Zinciri kur, ezber kendiliğinden olur.',
  'Hata defterin, en kişisel ders kitabın.',
  'Erteleme bir alışkanlık; başlamak da öyle. Hangisini besliyorsun?',
  'Sınavı kazananlar en çok çalışanlar değil, en düzenli çalışanlardır.',
  'Bir konu bitti mi? İşaretle. O küçük tik beynine "yapabiliyorum" der.',
  'Moralin bozuk olabilir, ama kalemin hâlâ elinde.',
  'Bugün bıraktığın yerden yarın devam etmek, sıfırdan başlamaktan kolaydır.',
  'İlk 5 dakika zor; sonrası akış.',
  'Uyku da çalışmanın parçası. Ezberler gece yerleşir.',
  'Su iç, kalk biraz yürü, sonra bir test daha.',
  'Başkalarının neti seni ilgilendirmez; senin dünkü netin ilgilendirir.',
  'Ders çalışmak bir maraton; nefesini ayarla, temponu koru.',
  'Bir soruya 3 dakikadan fazla takıldıysan işaretle, geç, sonra dön.',
  'Tekrar etmediğin konu, sınav günü yabancı gibi bakar.',
  'Özet çıkarmak, konuyu ikinci kez öğrenmektir.',
  'Kendi sesinle anlattığın konu unutulmaz.',
  'Bugün kendine bir söz ver ve tut. Güven böyle inşa edilir.',
  'Küçük hedefler, büyük hedeflerin yakıtıdır.',
  'Zor gün geçer. Yaptığın iş kalır.',
  'Yüzde yüz hazır hissetmeyi bekleme; başladıkça hazır olursun.',
  'Odak bir kas; her gün çalıştırdıkça güçlenir.',
  'Bir sayfa daha. Bir soru daha. Bir adım daha.',
  'Sınav bir gün; hazırlık her gün.',
  'En iyi zaman dündü. İkinci en iyi zaman şu an.',
  'Yapamıyorum değil, henüz yapamıyorum.',
  'Merak et: "Bu neden böyle?" sorusu en iyi öğretmen.',
  'Kalabalık bir sınıfta tek bir sıra senin. Onu kazanmak için çalışıyorsun.',
  'Bir hedefin varsa yorgunluk bile anlam kazanır.',
  'Kolay olsaydı herkes yapardı. Sen herkes değilsin.',
  'Gelecekteki üniversite kampüsünde yürüyen seni düşün. O, bugünkü sana teşekkür ediyor.',
  'Her konu bir kapı. Bugün bir kapı daha aç.',
  'Çalışma masan senin karargâhın. Düzenle, sahiplen.',
  'Bilmediğini kabul etmek, öğrenmenin en cesur adımıdır.',
  'Karma çalışma beynini zorlar; zorlanan beyin kalıcı öğrenir.',
  'Deneme sonrası analiz, denemenin kendisinden değerlidir.',
  'Dikkat dağıldığında nefes al, 10\'dan geriye say, kaldığın yere dön.',
  'Hız sınavda gelir; burada derinlik kazan.',
  'Bugün çözdüğün her soru, sınav günü tanıdık bir yüz olacak.',
  'İstikrar, yetenekten daha çok kapı açar.',
  'Kendini kimseyle kıyaslama; herkesin başlangıç çizgisi farklı.',
  'Bir şeyi on kez okumaktansa üç kez kendini test et.',
  'Az ama her gün, çok ama ara sıradan iyidir.',
  'Kendine yatırım yapıyorsun. Bu yatırımın faizi hayat boyu.',
  'Yarın sabah kalktığında "iyi ki dün çalışmışım" de.',
  'Yolun yarısında değilsen bile, dünden daha ilerisin.',
  'Her soru bir bulmaca; çöz ve keyfini çıkar.',
  'Unutmak normal; tekrar etmek çözüm.',
  'Hata yapmaktan korkma, aynı hatayı tekrar etmekten kork.',
  'Konsantrasyonun kısa mı? Kısa bloklarla çalış, ama çok blok yap.',
  'Hayallerini değil, alışkanlıklarını büyüt.',
  'Bitirdiğin her konu, sırtındaki yükü değil, elindeki gücü artırır.',
  'Bugünün işini bugüne sığdır; yarın kendi işiyle gelecek.',
  'Kendine "neden" diye sor; cevabın seni masaya geri getirir.',
  'Sen düzenli çalıştıkça zaman senin tarafına geçer.',
];

const _openers = <String>[
  '', '', '', '',
  '{ad}, ',
  '{ad}, bak: ',
  'Unutma {ad}: ',
  'Şunu bil: ',
  'Kısacası: ',
  'Bugünün notu: ',
  'Aklında olsun: ',
  'Bir hatırlatma: ',
  'Kendine söyle: ',
  'Hiç unutma: ',
  'Şimdi şunu düşün: ',
  'Kocaman bir gerçek: ',
  'Sessizce tekrarla: ',
  'Masaya oturunca hatırla: ',
  'Yorulduğunda bunu oku: ',
  'Sınav yolunda kural: ',
  'Koçundan not: ',
  'Kısa ve net: ',
  'Ufak bir sır: ',
  'Bugün için: ',
  'Kalemi alınca düşün: ',
  'Deneme öncesi hatırla: ',
  'Mola dönüşü: ',
  'Yarınki sen diyor ki: ',
  'Hedefin fısıldıyor: ',
];

const _cores = <String>[
  'Her gün biraz, sınav günü çok fark eder.',
  'Bir konuyu bitirmek için önce başlaman gerekir.',
  'Odak, en değerli sermayen.',
  'Yanlışların sana yol gösteriyor.',
  'Zorlandığın an büyüdüğün andır.',
  'Az ama düzenli çalışmak seni zirveye taşır.',
  'Sınavı bugün kazanıyorsun, haziranda sadece ilan ediliyor.',
  'Tekrar, kalıcılığın anahtarıdır.',
  'Bir soru daha, bir adım daha.',
  'Senin rakibin dünkü halin.',
  'Plan yaparsan zaman senin için çalışır.',
  'Küçük kazanımlar büyük sonuçlar doğurur.',
  'Bıraktığın yer, devam edeceğin yerdir.',
  'Merak eden öğrenir, öğrenen kazanır.',
  'Çalıştığın her dakika bir yatırımdır.',
  'İlk adım her zaman en zorudur, sonra yol açılır.',
  'Bugün attığın her tik, sınavda bir net demek.',
  'Hata yapmak öğrenmenin parçasıdır.',
  'Dinlenmek de planın bir parçasıdır.',
  'Bir test bitirmek, bir gün kazanmaktır.',
  'Düzen, yetenekten daha uzağa götürür.',
  'Anladığın konu kolay kolay unutulmaz.',
  'Başlamak için mükemmel anı bekleme.',
  'Seri devam ettikçe güç birikir.',
  'Kendine güven; buraya kadar geldin.',
  'Her konu, öncekinin üstüne inşa edilir.',
  'Biriken işler bölünürse küçülür.',
  'Sabırla çalışan, sınavda rahat eder.',
  'Netler bir gecede değil, her gecede artar.',
  'Telefonu uzağa koymak bir süper güçtür.',
  'Not almak, öğrenmenin ikinci adımıdır.',
  'Kendi sesinle anlattığın konu senindir.',
  'Bugün zor gelen soru yarın tanıdık gelecek.',
  'Kararlılık, motivasyondan daha uzun yaşar.',
  'Yapılmış küçük iş, planlanmış büyük işten iyidir.',
  'Kafandaki sınav, gerçeğinden büyüktür.',
  'Analiz edilen deneme, çözülen denemeden değerlidir.',
  'Bir dakikalık başlangıç, bir saatlik çalışmayı getirir.',
  'Öğrendiğini birine anlat, kalıcı olsun.',
  'Hedefine her gün biraz daha yaklaşıyorsun.',
  'Bilmediğini fark etmek, bilmenin ilk adımı.',
  'Çalışma masası seni bekliyor.',
  'Sınav bir maraton; tempoyu koru.',
  'Unuttuğun konu bir tekrar uzağında.',
  'Kendinle yaptığın anlaşmayı tut.',
  'Zor konular sabır ister, sabır da zaman.',
  'Her gün bir öncekinden biraz daha iyi ol.',
  'Kendine yatırım asla boşa gitmez.',
  'Dağınık zihin, düzenli masayla toparlanır.',
  'Sen çalıştıkça şans da sana çalışır.',
  'Bugünün emeği yarının özgürlüğüdür.',
  'Her soru, sınav salonunda bir dost.',
  'Hazır hissetmek, başladıktan sonra gelir.',
  'İlerleme yavaş olabilir, ama ilerlemedir.',
  'Bir hedefin varsa yolun da vardır.',
  'Kolay pes etme; en güzel kısım genelde sonda.',
  'Beynin zorlandıkça güçleniyor.',
  'Kısa molalar, uzun odak getirir.',
  'Doğru yöntem, uzun saatlerden iyidir.',
  'Bitirmek, mükemmel olmaktan önemlidir.',
  'Bugün de masaya oturdun; bu bile bir zafer.',
];

const _closers = <String>[
  '', '', '', '', '', '',
  'Devam.',
  'Hadi!',
  'Sen yaparsın.',
  'Haydi başla.',
  'Durmak yok.',
  'Bir adım daha.',
  'Yolun açık olsun.',
  'Kendine güven.',
  'Az kaldı.',
  'Hedef net.',
  'Şimdi tam zamanı.',
  'Bu senin yılın.',
  'Pes etmek yok.',
  'Odaklan ve başla.',
  'Gerisi gelir.',
  'Gurur duy.',
  'İnan, olacak.',
  'Ritmi koru.',
  'Haydi bakalım.',
  'Sonuna kadar.',
];
