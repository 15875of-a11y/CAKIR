# Plotter Studio

GRBL / FluidNC (CoreXY) pen plotter için G-code stüdyosu. Bilgisayarda ve telefonda çalışır, tek bir HTML dosyasıdır, internet gerektirmez.

## Nasıl açılır?

| Yol | Ne zaman | Makineye Wi‑Fi bağlantısı |
|---|---|---|
| **Dosyadan aç**: `docs/plotter.html` dosyasını indir, Chrome/Edge ile aç | Bilgisayarda tam kullanım | ✓ Wi‑Fi + ✓ USB |
| **Makinenin kendisinden**: `docs/plotter.html.gz` dosyasını FluidNC → Flash'a yükle, `http://192.168.0.1/plotter.html` aç | Telefonda tam kullanım | ✓ (adres otomatik) |
| **GitHub Pages**: https://15875of-a11y.github.io/CAKIR/ (main dalı, `/docs` klasörü) | Telefona “Ana ekrana ekle” ile uygulama gibi | ✗ (https → http engellenir), USB ✓ |

> Not: Güvenli (https) bir sayfadan evdeki `http://192.168.x.x` makineye bağlanmayı tarayıcılar engeller. Wi‑Fi ile çizdirmek için uygulamayı dosyadan veya makineden aç; ya da G-code'u indir/kopyala ve FluidNC arayüzünden yükle (videodaki yöntem).

## Özellikler

- **A4 tuval** (A3/A5/A6/Letter/özel, dikey/yatay), makine alanı ve 0,0 noktası görünür; sürükle, köşeden boyutlandır, döndür, aynala, ortala, kâğıda sığdır; mıknatıslı hizalama, geri al/yinele, kısayollar, mobilde iki parmakla yakınlaştırma.
- **Yazı**: 18 tek çizgili (Hershey/EMS) font — **Türkçe karakterler** (ç ğ ı İ ö ş ü) dahil; büyüklük, harf/satır aralığı, hizalama, italik, **kalınlık** (çok geçiş), **el yazısı doğallığı**, **otomatik satır kaydırma**. Kendi TTF/OTF fontunu yükle (dış hat + dolgu).
- **Fotoğraf / PNG → çizim**: Tarama, Çapraz tarama, **Gölgeleme** (fotoğraflar için tonlu), Dış hat, Dalga, Spiral, Nokta. Eşik, koyu/açık kısım seçimi, dolgu yüzdesi, duvar sayısı, açı, parlaklık, kontrast, detay. Fotoğrafı otomatik algılar.
- **SVG** içe aktarma (dolgu taramalı), **şekiller** (dikdörtgen, daire, çokgen, yıldız, kalp, spiral, ızgara, dalga, çiçek).
- **G-code yapıştır / yükle** → A4'te **gerçek konumunda** görünür; taşı, büyüt, döndür, “Orijinal konum”. Kalem algılama (Z / M3-M5 / G0-G1), G2/G3 yaylar.
- **Canlı istatistik**: tahmini süre (ivme + köşe yavaşlaması ile, GRBL planlayıcısı gibi), çizilen yol (m), boşta gidiş, çizgi sayısı, kalem kaldırma, **motor adımı** (CoreXY), G-code satırı, ortalama hız.
- **Optimizasyon**: en yakın komşu yol sıralama, ters yönde çizim, zikzak tarama birleştirme (az kalem kaldırma), kırpma, sadeleştirme, çoklu geçiş, çok renkli kalemde M0 duraklatma.
- **Simülasyon**: çizimi gerçek zamanlamayla oynat (1×–200×), ileri-geri sar, **video olarak kaydet** (30 sn time‑lapse).
- **Makine**: FluidNC Wi‑Fi (WebSocket + HTTP), **USB (Web Serial)**, **Demo makine**. Home, kilit aç, reset, jog, kalem yukarı/aşağı, 0,0 ayarla, Makro 0/1/2 (kâğıt turu, köşe), çizim alanı turu, terminal. Gönderim: **dosyayı yükle & çalıştır** veya canlı akış; ilerleme, kalan süre, duraklat/devam/durdur; tuvalde canlı kafa konumu.
- **“Kâğıdı yerleştirdin mi?”** kontrol listesi (home, kalem, kâğıt) — videodaki akış.
- **Kamera ile kaydet**: telefonu makinenin üstüne koy; ilerleme/süre/konum videonun üstüne yazılır.
- **Asistan**: kâğıttan taşma, makine alanı dışı, yazı kalem için küçük, dolgu çok sık, kalem türüne göre hız, ivme, iniş beklemesi, kalem ömrü… uyarıları.
- **Veritabanı (IndexedDB)**: çizimler (otomatik kayıt + önizleme), iş geçmişi (süre: tahmini/gerçek, not, puan, tekrar yerleştir/indir), **kalem profilleri** (renk, uç, hız, Z, bekleme, **ömür takibi**), makine profilleri, yedek al/yükle.
- **Rehber**: videodaki config.yaml ayarları (CoreXY yön sorunları, home, servo, idle_ms, ivme, makrolar), adım/mm ve kalibrasyon hesaplayıcı, config.yaml parçası üretici, güzel yazı ipuçları.

## ÇAKIR bağlantısı

ÇAKIR (YKS ajandası) metni `…/CAKIR/#cakir=<base64url JSON>` ile gönderir (`{name, text, size?, jitter?}`). Plotter Studio açılınca yeni bir çizim oluşturur, metni `hershey_script_1` el yazısı fontu, satır kaydırma ve el yazısı doğallığıyla yerleştirir ve bağlantıdaki veriyi adres çubuğundan siler.

## Geliştirme

```bash
cd plotter-studio
npm install
npm run dev       # geliştirme sunucusu
npm run deploy    # tek dosya derle → ../docs (index.html, plotter.html, plotter.html.gz)
```

React + TypeScript + Vite, Zustand, Dexie (IndexedDB), opentype.js. Fontlar: `hersheytext` (MIT) içindeki Hershey (kamu malı) ve EMS (SIL OFL) SVG fontları.
