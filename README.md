# ÇAKIR — Kişisel YKS Ajandası

ÇAKIR, YKS'ye hazırlanan bir öğrencinin bütün yolculuğunu tek ekranda toplar:

- **Geri sayım:** YKS'ye kalan gün, hafta ve saat. Sayı her gün kendiliğinden güncellenir.
- **Konu ağacı:** Maarif Modeli 9-10-11. sınıf konuları ayrı listelenir: **TYT (1. Aşama)** ve **AYT (2. Aşama)**. Yapı Ders → Ünite/Tema → Kazanım şeklindedir. Her kazanımın kodu (9.1.1, 10.2.3 …), hedef süresi ve hedef soru sayısı vardır.
- **Karma ajanda:** Plan otomatik oluşturulur. Her gün farklı dersler çalışılır, her ders kendi içinde sıradaki konuyla ilerler (üslü → köklü → …). Bir dersten 3 konu bitince o derse ait bir "Karma Çalışma" gelir. Biten konular 1-3-7-21-45 gün sonra tekrar olarak ajandaya döner. Haftada bir deneme ve deneme analizi planlanır.
- **Denemeler:** TYT ve AYT için ders ders doğru/yanlış girilir. Net (D − Y/4) otomatik hesaplanır. Gelişim grafiği ve ders ortalamaları gösterilir.
- **Kayıtlar:** Her konu için çözülen soru, doğru/yanlış ve süre tutulur. Notlar eklenebilir.
- **Veri:** Her şey yalnızca cihazda saklanır. Yedek kopyalanabilir ve geri yüklenebilir. Konular Excel'den kopyala-yapıştır ile eklenebilir.

## Deneme analizi

- Her denemede bölümlerin soru sayısı değiştirilebilir (yayınevine göre farklı olabiliyor).
- Her dersin altından yanlış/boş yapılan konular işaretlenir, kaç soru kaçtığı girilir.
- Analiz sayfası: genel yorum, bölüm bölüm seviye ve hangi tür kaynağa geçilmesi gerektiği, eksik konuların yol haritası (kaç saatte kapanır, kaç net getirir) ve "Ajandaya dağıt".
- Denemeler sekmesinde son 5 denemenin eksik haritası.
- **PDF sonuç karnesi:** PDF'i yapay zekâya gönder; uygulamanın okuyacağı metni hazırlar, sen de Denemeler → + → "Sonuç metnini yapıştır" ile eklersin.

## Adım adım çalışma oturumu ("Nasıl? Başla")

Her görevin kartında **Nasıl? Başla** var. Görev; hazırlık, konu anlatımı (video ya da kitap), çözümlü örnek, test, yanlış analizi ve özet adımlarına bölünür, her adımda ne yapılacağı madde madde yazar. Adımlar dersin tipine göre değişir (işlem dersi / bilgi dersi / Türkçe), okulda işlenen konuda video yerine okul notu önerilir. "Aklına takılanlar" bölümü "video mu kitap mı, not alayım mı, süre mi tutayım, takılırsam ne yapayım" gibi soruları cevaplar.

**Süre odaklı değil, iş odaklı.** Geri sayım yok; kronometre ileri sayar ve işi bitirince **Bu adım bitti**ye basılır. Her adımda bir aralık görünür: ⚡ çok iyi (planın ≤%75'i), 🎯 optimum (~plan), 🐢 fazla ama sorun değil. Test adımında çözülen soru +1/+5 ile sayılır, soru başı süre gösterilir. Süre görevin içinde saklanır; ekrandan çıkınca da saymaya devam eder. Bitince ölçülen süre ve soru sayısı sonuç ekranına kendiliğinden gelir.

**Gerçekçi plan.** Son bitirilen görevlerdeki gerçek süre / planlanan süre oranının medyanı kişisel hız katsayısıdır (en az 3 ölçüm, 0,6–2 arası). Plan bu katsayıya göre güne daha az ya da daha çok iş koyar; günün akışında saat yerine sıra ve "~X dk" yazar.

## Pen plotter bağlantısı (Plotter Studio)

ÇAKIR, aynı repodaki Plotter Studio'yu (GRBL/FluidNC pen plotter G-code stüdyosu) bilir. Ayarlar → "Pen plotter'ım var" açıkken:

- Performans/proje sınavlarının editöründe ve ödev editöründe **"Plotter'la yaz"** var. Yazdığın metin Plotter Studio'ya `#cakir=<base64url JSON>` bağlantısıyla gider; Plotter Studio yeni bir çizimde metni el yazısı fontuyla (satır kaydırmalı, el yazısı doğallığı açık) A4'e yerleştirir. Oradan G-code üretip makineye gönderirsin. Sayfa ve çizim süresi tahmini de gösterilir.
- Bekleyen performanslar **100 sayılır**; "70 ortalama için kaç almalıyım" hesabı yalnız yazılılara dağıtılır.
- Yaklaşan (14 gün) performans/projeler Koç'ta "içerik + plotter" görevi olarak çıkar.

## Haftalık program ve dershane

- **Haftalık program** (Ayarlar ya da Koç → Dershane → Program): okul, yol, dershane dersi, kütüphane, evde çalışma ve koçluk blokları. Plan her güne, o günkü kütüphane/ev bloklarının süresi kadar iş koyar (her 50 dakikaya 10 dakika mola düşülür).
- **Günün akışı** (Bugün): günün saat saat programı. Ödevler ve görevler çalışma bloklarına yerleşir; sığmayanlar için uyarı çıkar.
- **Haftalık soru** (hedef 500, değiştirilebilir): ajanda görevleri, ödevler ve "Soru ekle" ile girilen sorular toplanır. Ders ders özet kopyalanıp dershane listesine yazılabilir.
- **Ödevler**: koçun verdiği ödev teslim gününe kadar günlere eşit pay edilir. Teslimi yaklaşınca ve soru hedefinin gerisinde kalınca Koç uyarır.

## Okul notları

Koç → "Okul sınavları ve notlar" → Tümü. Her yazılı/performans için ders, dönem, tarih, not ve **sınav konuları** girilir. Uygulama ders ve dönem ortalamasını (ders saatine göre ağırlıklı) hesaplar, kalan sınavlarda 50/70/85 ortalama için kaç alman gerektiğini söyler. Yaklaşan sınavlar ve düşük notlar Koç önerilerine düşer.

**OYS raporu (Excel):** e-Okul'dan indirilen "OYS_Öğrenci_Raporu_…xlsx" dosyaları Okul notları ekranındaki yükle simgesiyle (birden çok seçilebilir) içe alınır. Her sorunun hangi kazanımdan ne kadar puan getirdiği okunur, kazanımlar 11. sınıf konularına bağlanır, %60'ın altındakiler Koç önerisi olur. Önceden girilmiş e-Okul notu korunur.

Okul notları ekranında ayrıca **devamsızlık** (özürsüz 10 / toplam 30 gün sınırı) ve **diploma notu / OBP tahmini** (9-12 yıl sonu ortalamaları → OBP = diploma × 5, YKS'ye katkı OBP × 0,12) vardır.

e-Okul/EBA'ya doğrudan bağlanılamaz (açık API yok, şifre gerekir). Bunun yerine not ekranının görüntüsünü yapay zekâya at, verdiği `#ÇAKIR-OKUL` metnini Okul notları ekranındaki yapıştır simgesine yapıştır:

```
#ÇAKIR-OKUL
dönem: 1
Matematik | Yazılı 1 | 08.11.2026 | 58 | ayt-mat-11-1-1; ayt-mat-11-1-2
Fizik | Yazılı 2 | 17.12.2026 | - | ayt-fiz-11-1-3
Seçmeli Kimya (4 saat) | Yazılı 1 | - | 70
> Standart Oluşum Entalpisiyle Tepkime Entalpisi Hesaplama | 35 | 15
devamsızlık: özürlü 8; özürsüz 3
yılsonu: 9=70,46; 10=70,81
```

## Hesaplar ve admin paneli (Supabase)

Bulut bağlanınca uygulama açılışta giriş/kayıt ister. **İlk kayıt olan kişi otomatik admin olur.** Çalışma verileri telefonda kalır; buluta giriş saatleri, uygulamada geçen süre, bitirilen görevler/ödevler, soru kayıtları, denemeler ve haftalık özet gider. Her kullanıcının tam yedeği de buluta alınır (sadece kendisi görür).

**Admin paneli** (Bugün ekranındaki kalkan simgesi ya da Ayarlar → Hesap ve bulut):

- **Genel:** kullanıcı sayısı, şu an çevrimiçi olanlar, bugün girenler, son 7 günün toplam uygulama süresi, dikkat listesi (2 gündür girmeyen, soru hedefinin gerisinde kalan, görevini bitirmeyen), haftalık soru sıralaması.
- **Kullanıcılar:** arama ve sıralama; herkesin bugün/hafta süresi, giriş sayısı, haftalık soru ilerlemesi. Kişiye tıklayınca: süreler, bugünkü plan, biten konu, son deneme, 7 günlük grafik, girişler (saat saat), etkinlikler, gönderilen komutlar ve durumları, admin notu. Menüden isim düzenle, admin yap/kaldır, hesabı dondur/aç.
- **Komutlar:** herkese ya da seçilen kişilere **görev** (o günün planına eklenir), **ödev** (dershane ödevlerine eklenir), **soru hedefi** (haftalık hedefi değiştirir) veya **mesaj** (Bugün ekranında kart). Her komutta kim gördü, kim yaptı, kaç soru/dakika ile yaptı görünür; durdurulabilir, silinebilir.
- **Girişler:** gün gün kim, saat kaçta girdi, ne kadar kaldı, hangi cihazdan.
- **Etkinlik:** tüm kullanıcıların görev, soru, ödev ve deneme kayıtları; kişiye ve türe göre süzülür.

Bulut kurulmadan Ayarlar → **Admin paneli (önizleme)** ile örnek verilerle görülebilir.

### Kurulum (bir kere)

1. https://supabase.com → ücretsiz hesap → **New project** (bölge: Frankfurt).
2. **SQL Editor → New query** → `supabase/schema.sql` dosyasının tamamını yapıştır → **Run**.
3. **Authentication → Sign In / Providers → Email**: "Confirm email" kapatılırsa kayıt olan hemen girer (açık kalırsa mail onayı gerekir).
4. **Project Settings → API**: `Project URL` ve `publishable` (ya da `anon`) anahtarını al. Bu anahtar herkese açık olabilir; verileri veritabanı kuralları (RLS) korur. `service_role`/`secret` anahtarını **asla** paylaşma.
5. Uygulamada ilk sen kayıt ol (admin olursun). Herkesin aynı buluta bağlanması için URL ve anahtar derlemeye gömülür:
   `flutter build web ... --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
   Denemek için Ayarlar → Bulut bağlantısı'na da yazılabilir.

## Koç ve konu rehberleri

- **Koç sekmesi:** durum raporu ("böyle gidersek konular ne zaman biter?"), okulda bu hafta işlenen konular, editörün önerileri (geciken tekrarlar, zayıf ve yarım kalan konular, sıradaki konu, deneme analizi) ve kaynak yol haritası.
- **PDF işaretle:** Analiz PDF'lerini ve kitapçıkları fosforlu kalemle çalışma bölümü (`web/pdf`). Yazıyı seç, sağ tıkla, Vurgula ya da Altını çiz de; not ekle, işaretli hâlini PDF olarak kaydet. Kendi adresinde de açılır ve bilgisayara ayrı uygulama olarak kurulur: `/CAKIR/pdf/`.
- **Konu rehberi:** her konu için ders öncesi bilmen gerekenler, hoca anlatırken dikkat edeceklerin, hocaya sorabileceğin sorular, sık hatalar ve işaretlenebilir kontrol listesi. Şu an 11. sınıfın 82 konusu yazılı; diğer konularda genel çalışma adımları çıkar.
- Rehberler `data/guides/*.txt` dosyalarında düz metin olarak durur. Düzenledikten sonra `python3 tool/build_guides.py` çalıştır.

## iPhone'da kullanmak (Ana Ekrana Ekle)

1. Kod `main` dalına geldiğinde GitHub Pages siteyi `docs/` klasöründen yayınlar.
   Adres: `https://15875of-a11y.github.io/CAKIR/cakir/`
2. iPhone'da bu adresi **Safari** ile aç. **Paylaş → Ana Ekrana Ekle**'ye bas.
3. Ana ekranda ÇAKIR ikonu çıkar. Açınca tam ekran uygulama gibi çalışır.

> Veriler telefonda saklanır. Ara ara **Ayarlar → Yedeği kopyala** ile yedek alıp Notlar'a yapıştırmanı öneririm.

## Android (APK)

Her push'ta "ÇAKIR derleme" iş akışı bir APK üretir. Dosyayı GitHub → **Actions** → son çalışma → **Artifacts → cakir-apk** yolundan indirebilirsin.

## Konu listesini düzenlemek

Konular `data/curriculum.txt` dosyasında okunabilir bir biçimde durur:

```
#subject tyt-mat | Matematik | MAT | 8B5CF6 | 75 | 50
## 9 | Sayılar
- Üslü İfadeler
- Köklü İfadeler | 60 | 40      ← isteğe bağlı: dk | soru
```

Dosyayı düzenledikten sonra JSON'u yeniden üret:

```bash
python3 tool/build_curriculum.py
```

Kazanım kodları sırayla otomatik verilir (sınıf.ünite.konu). Uygulamanın içinden de
**Ayarlar → Konu ekle (CSV / Excel)** yoluyla şu sütunlarla toplu ekleme yapılabilir:

```
Sınav | Ders | Sınıf | Ünite | Konu | Kod | Dk | Soru
```

> Konu listesi, MEB Türkiye Yüzyılı Maarif Modeli programlarının tema/ünite yapısından
> derlenmiş bir **taslaktır**. ÖSYM 2028 YKS kapsamını resmî olarak açıkladığında
> güncellenmelidir.

## Geliştirme

```bash
flutter pub get
flutter run -d chrome          # web
flutter build web --release --no-web-resources-cdn
flutter build apk --release    # Android
python3 tool/make_icons.py     # ikonları yeniden üret
```

Proje yapısı:

| Dosya | Ne işe yarar |
|---|---|
| `lib/models.dart` | Müfredat, ilerleme, görev, deneme modelleri |
| `lib/state.dart` | Uygulama durumu ve kalıcı kayıt (shared_preferences) |
| `lib/planner.dart` | Karma plan algoritması |
| `lib/screens/` | Bugün, Konular, Ajanda, Denemeler, Ayarlar ekranları |
| `data/curriculum.txt` | Düzenlenebilir konu listesi kaynağı |
| `assets/curriculum.json` | Uygulamanın okuduğu üretilmiş konu listesi |

---

## Bu repodaki diğer proje: Plotter Studio

GRBL / FluidNC pen plotter G-code stüdyosu → [`plotter-studio/`](plotter-studio/README.md)

Hazır uygulama (tek dosya): [`docs/plotter.html`](docs/plotter.html)

İkisi de GitHub Pages'te `docs/` klasöründen yayınlanır: Plotter kökte, ÇAKIR `docs/cakir/` altında.

### ÇAKIR web sürümünü güncellemek

```bash
tool/publish_web.sh
```

Derler, `docs/cakir`'e kopyalar ve dosyalara sürüm damgası (`?v=...`) ekler; böylece telefon GitHub Pages önbelleğindeki eski sürümü değil yenisini yükler.
