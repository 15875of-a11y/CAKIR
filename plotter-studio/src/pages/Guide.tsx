import { useState } from 'react';
import { Card, Field, Num, Btn, Seg } from '../components/ui';
import { checklist } from '../lib/advisor';
import { useStore } from '../store';
import { BookOpen, Calculator, Compass, Home, Cog, Zap, PenLine, ListChecks, FileCode2, Copy } from 'lucide-react';

export function GuidePage() {
  const m = useStore((s) => s.machine());
  const [motor, setMotor] = useState(200), [micro, setMicro] = useState(16), [teeth, setTeeth] = useState(20), [pitch, setPitch] = useState(2);
  const spm = (motor * micro) / (teeth * pitch);
  const [cur, setCur] = useState(m.stepsPerMm), [cmdD, setCmdD] = useState(100), [meas, setMeas] = useState(100);
  const newSpm = meas > 0 ? (cur * cmdD) / meas : 0;
  const [dir, setDir] = useState<'both' | 'y' | 'x'>('both');
  const [sw, setSw] = useState<'max' | 'min'>('min');
  const yaml = `axes:
  x:
    steps_per_mm: ${(+newSpm.toFixed(3)) || m.stepsPerMm}
    max_rate_mm_per_min: ${m.maxRate}
    acceleration_mm_per_sec2: ${m.accel}
    max_travel_mm: ${m.bedW}
    soft_limits: true
    homing:
      cycle: 2
      positive_direction: ${sw === 'max'}
      mpos_mm: ${sw === 'max' ? m.bedW : 0}
      pulloff_mm: 3
  y:
    steps_per_mm: ${(+newSpm.toFixed(3)) || m.stepsPerMm}
    max_rate_mm_per_min: ${m.maxRate}
    acceleration_mm_per_sec2: ${m.accel}
    max_travel_mm: ${m.bedH}
    soft_limits: true
    homing:
      cycle: 1
      positive_direction: ${sw === 'max'}
      mpos_mm: ${sw === 'max' ? m.bedH : 0}
      pulloff_mm: 3`;
  return (
    <div className="page guide">
      <div className="page-head"><div><h1>Rehber</h1><p>CoreXY pen plotter kurulumu, config.yaml ayarları ve iyi yazı için ipuçları — hesaplayıcılarla.</p></div></div>
      <div className="grid g2" style={{ alignItems: 'start' }}>
        <div className="grid">
          <Card title="Her çizimden önce" icon={<ListChecks size={15} />}>
            <ol className="steps-list">{checklist.map((c, i) => <li key={i}>{c}</li>)}</ol>
          </Card>
          <Card title="Güzel yazı için ipuçları" icon={<PenLine size={15} />}>
            <ul>
              <li><b>Tek çizgili (Hershey) fontları kullan.</b> Normal fontlar dış hat olarak çizilir, “boş harf” gibi görünür. El yazısı için <i>Script</i>, okunaklı yazı için <i>Sans</i> veya <i>Readability</i>.</li>
              <li><b>Harf yüksekliği ≥ kalem ucu × 8.</b> 0.4 mm uçla en az ~3.5 mm. Asistan küçük yazıda seni uyarır.</li>
              <li><b>Hız kalem türüne göre:</b> fineliner ~3000, tükenmez ~2000, jel ~1500 mm/dk. Hızlı gidince mürekkep atlar, çizgi kesik çıkar.</li>
              <li><b>İniş beklemesi 0.1–0.2 sn.</b> Servo inmeden çizim başlarsa harflerin başı eksik kalır.</li>
              <li><b>Kâğıdı bantla sabitle.</b> Çizim sırasında kayarsa harfler bozulur. Önce müsvedde kâğıtta dene.</li>
              <li><b>Daha kalın yazı:</b> “Kalınlık” ayarını artır (aynı harfi hafif kaydırarak tekrar çizer) veya Ayarlar → Geçiş sayısı.</li>
              <li><b>El yazısı hissi:</b> Script font + 5–8° eğiklik + biraz harf aralığı.</li>
              <li><b>Türkçe karakterler</b> (ç ğ ı İ ö ş ü) tüm tek çizgi fontlarda çalışır.</li>
            </ul>
          </Card>
          <Card title="Yön sorunları (CoreXY)" icon={<Compass size={15} />}>
            <p>Önce <b>1 mm</b> ile <code>X+</code> ve <code>Y+</code> bas, nereye gittiğine bak. CoreXY’de bir motorun yönü hem X’i hem Y’yi değiştirir, bu yüzden üç durum var:</p>
            <Seg value={dir} onChange={setDir} options={[{ value: 'both', label: 'İkisi de ters' }, { value: 'y', label: 'Sadece Y ters' }, { value: 'x', label: 'Sadece X ters' }]} />
            <div className="callout" style={{ marginTop: 10 }}>
              {dir === 'both' && <span><b>X+ → eksiye, Y+ → eksiye gidiyorsa:</b> iki motorun <code>direction_pin</code> satırındaki <code>:low</code> ekini kaldır (yoksa ekle).</span>}
              {dir === 'y' && <span><b>Sadece Y ters:</b> iki motorun pinlerini karşılıklı <b>takas et</b>, <code>:low</code> eklerine dokunma.</span>}
              {dir === 'x' && <span><b>Sadece X ters:</b> hem pinleri <b>takas et</b> hem ikisinin <code>:low</code> ekini değiştir.</span>}
            </div>
          </Card>
          <Card title="Home (referans) ayarı" icon={<Home size={15} />}>
            <Seg value={sw} onChange={setSw} options={[{ value: 'min', label: 'Switch solda / aşağıda' }, { value: 'max', label: 'Switch sağda / yukarıda' }]} />
            <ul style={{ marginTop: 10 }}>
              <li>{sw === 'max' ? <>İki eksende de <code>positive_direction: true</code>, <code>mpos_mm</code> = <code>max_travel_mm</code>.</> : <>İki eksende de <code>positive_direction: false</code>, <code>mpos_mm: 0</code>.</>}</li>
              <li><b>Cycle numaraları farklı olmalı</b> (ör. Y=1, X=2). CoreXY’de iki eksen aynı anda referans alamaz.</li>
              <li>Switch’e çarpıp kalıyorsa <code>pulloff_mm</code>’yi artır (örn. 3 mm: değdikten sonra 3 mm geri gelir).</li>
              <li>Home sonrası (After Homing makrosu) kalem kalkar, köşeye gider, orayı sıfır kabul eder ve kalemi indirir — kalemi burada tak.</li>
            </ul>
          </Card>
          <Card title="Servo, motor ve hız ayarları" icon={<Cog size={15} />}>
            <ul>
              <li><b>Servo ters çalışıyorsa</b> (yukarı deyince iniyorsa) min ve max pulse değerlerinin yerini değiştir.</li>
              <li><b>Servo titriyorsa</b> aralığı daralt: 1000–2000 yerine 1200–1800 dene.</li>
              <li>Z ekseninde <code>cycle: -1</code> değerini <b>0 yapma</b>, yoksa Z referanssız sayılır.</li>
              <li><b>Komut yokken kafa elle dönüyorsa:</b> <code>stepping</code> altında <code>idle_ms: 255</code> yap (255 = motorları asla kapatma).</li>
              <li><b>Köşelerden ses geliyor, çizgiler kayıyorsa</b> önce ivmeyi düşür, hızı değil (200 → 120).</li>
              <li>Ölçüler büyükse/küçükse yandaki hesaplayıcıyla yeni <code>steps_per_mm</code> bul — CoreXY’de iki eksene <b>aynı</b> değer yazılır.</li>
              <li><code>soft_limits: true</code> iken makine sınırın üstüne gitmez. Alanı değiştirirsen Makro 0 (kâğıt turu) sayılarını da güncelle.</li>
            </ul>
          </Card>
        </div>
        <div className="grid">
          <Card title="Adım / mm hesaplayıcı" icon={<Calculator size={15} />}>
            <div className="cols2">
              <Field label="Motor adım / tur"><Num value={motor} onChange={setMotor} /></Field>
              <Field label="Mikro adım" hint="TMC2208"><Num value={micro} onChange={setMicro} /></Field>
              <Field label="Kasnak diş sayısı"><Num value={teeth} onChange={setTeeth} /></Field>
              <Field label="Kayış adımı" hint="GT2 = 2"><Num value={pitch} onChange={setPitch} suffix="mm" /></Field>
            </div>
            <div className="hero-time"><div><small>steps_per_mm (X ve Y)</small><b>{spm.toFixed(3)}</b></div><Btn size="sm" variant="soft" onClick={() => { useStore.getState().saveMachine({ ...m, stepsPerMm: +spm.toFixed(3) }); setCur(+spm.toFixed(3)); }}>Profile kaydet</Btn></div>
          </Card>
          <Card title="Ölçü düzeltme (kalibrasyon)" icon={<Calculator size={15} />}>
            <p className="small muted" style={{ marginTop: 0 }}>Makineye “100 mm git” de, cetvelle ölç. Yeni değer = eski × istenen ÷ ölçülen.</p>
            <div className="cols3">
              <Field label="Şu anki değer"><Num value={cur} onChange={setCur} /></Field>
              <Field label="İstenen"><Num value={cmdD} onChange={setCmdD} suffix="mm" /></Field>
              <Field label="Ölçülen"><Num value={meas} onChange={setMeas} suffix="mm" /></Field>
            </div>
            <div className="hero-time"><div><small>Yeni steps_per_mm</small><b>{newSpm.toFixed(3)}</b></div><Btn size="sm" variant="soft" onClick={() => useStore.getState().saveMachine({ ...m, stepsPerMm: +newSpm.toFixed(3) })}>Profile kaydet</Btn></div>
          </Card>
          <Card title="config.yaml parçası" icon={<FileCode2 size={15} />} actions={<Btn size="sm" variant="soft" icon={<Copy size={14} />} onClick={() => { navigator.clipboard.writeText(yaml); useStore.getState().toast('Kopyalandı', 'ok'); }}>Kopyala</Btn>}>
            <p className="small muted" style={{ marginTop: 0 }}>Makine profiline göre eksen ayarların. Motor pinleri kartına özel olduğu için burada yok — kendi config.yaml’ındaki <code>motor0</code> bölümlerini koru.</p>
            <pre className="code">{yaml}</pre>
          </Card>
          <Card title="FluidNC kurulumu (özet)" icon={<Zap size={15} />}>
            <ol className="steps-list">
              <li>Kurulum sayfasında ESP32’yi USB ile bağla, “Fresh Install” → Wi‑Fi → WebUI v3 seç ve yükle.</li>
              <li>Telefon/bilgisayarda <b>FluidNC</b> Wi‑Fi ağına bağlan, arayüzü aç.</li>
              <li>SD/Dosyalar → Flash: varsayılan config.yaml’ı sil, kendi config.yaml’ını “Upload File” ile yükle.</li>
              <li>ESP’yi resetle (kapat-aç veya <code>$Bye</code>). Alarm vermesi normal: home al.</li>
              <li>Ev ağına bağlamak istersen: <code>$Sta/SSID=AğAdı</code>, <code>$Sta/Password=şifre</code>, <code>$WiFi/Mode=STA&gt;AP</code> — bağlanamazsa kendi ağını yeniden açar.</li>
              <li>Bu uygulamada Makine → Wi‑Fi → adres (varsayılan <code>192.168.0.1</code>) ile bağlan.</li>
            </ol>
          </Card>
          <Card title="Kısayollar" icon={<BookOpen size={15} />}>
            <ul>
              <li><span className="kbd">Ctrl+S</span> kaydet • <span className="kbd">Ctrl+Z</span>/<span className="kbd">Ctrl+Y</span> geri/ileri</li>
              <li><span className="kbd">Del</span> sil • <span className="kbd">Ctrl+D</span> çoğalt • <span className="kbd">Oklar</span> 1 mm (<span className="kbd">Shift</span> 10 mm)</li>
              <li><span className="kbd">Fare tekerleği</span> yakınlaş • <span className="kbd">Boş alanı sürükle</span> kaydır • iki parmak = yakınlaş</li>
              <li>Görsel / SVG / G-code dosyasını doğrudan tuvale sürükleyip bırakabilirsin. Ctrl+V ile panodaki görsel veya G-code yapıştırılır.</li>
            </ul>
          </Card>
        </div>
      </div>
    </div>
  );
}
