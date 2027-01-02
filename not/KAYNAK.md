# ÇAKIR Not

iPad için el yazısı not defteri: Apple'ın kurşun kalemi, kendi yazından yapılan etiketler ve kategorileri, şekiller, hazır kâğıtlar.

## Temel

Uygulama, MIT lisanslı açık kaynak [OwlLuna](https://github.com/owaisazmal/OwlLuna) projesinin `ec56b2c` sürümü üzerine kuruludur (© 2024-2026 Owais Khan, lisans: [LICENSE](LICENSE)). Kaynak klasörlerinin adları, yukarıdaki projeden gelecek düzeltmeler kolay alınabilsin diye aynı bırakıldı.

## Derleme

Derleme GitHub'ın Mac'inde yapılır (`.github/workflows/not.yml`) ve imzasız bir kurulum dosyası (`CAKIR-Not.ipa`) verir. İmzayı, kuran kişinin kendi Apple hesabı atar.

## Kurulum dosyasını yayınlama

`ÇAKIR Not yayın` (`.github/workflows/not-yayin.yml`) başarılı bir derlemenin dosyasını `not` sürümüne koyar. Kurulum sayfası `docs/not/` klasöründedir; oradaki iPad görüntülerini `ÇAKIR Not vitrin` (`.github/workflows/not-vitrin.yml`) çeker.

Örnek defterdeki el yazısı (`OwlLunaTests/vitrin.json`), Caveat yazı tipinin (© The Caveat Project Authors, SIL Open Font License 1.1) harflerinin orta çizgilerinden üretildi. Uygulamanın içinde yoktur.
