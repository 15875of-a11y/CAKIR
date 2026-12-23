#!/usr/bin/env python3
"""Resmî YÖK Atlas verisinden sıralama modelini üretir → assets/yks_data.json.

Kaynaklar (resmî, YÖK Atlas açık servisleri):
  - /api/netler/search        : program bazında yerleşen SON adayın taban (yerleştirme) puanı,
                                OBP'si, OBP katsayısı ve alt test netleri (2024, 2025).
  - /api/tercih-kilavuz/search: program bazında en küçük puan ve başarı sırası
                                (minPuan1/basariSirasi1 = 2025, minPuan2/basariSirasi2 = 2024).
  - ÖSYM 2026-YKS Sayısal Bilgiler (dokuman.osym.gov.tr): test ortalamaları, standart sapmalar,
    aday sayıları (bilgi ve çapraz kontrol için).

Konu soru sıklığı (RESMÎ DEĞİL, derleme): kullanıcının paylaştığı "Maarif Modeli 9-10-11 ve ÖSYM
Analizi" raporundaki 2018–2026 derlemesi (kaynak: ertansinansahin.com, 9 TYT + 9 AYT).

Kullanım: python3 tool/fetch_yks_data.py [ham_veri_klasoru]
"""
import json, math, os, sys, time, urllib.request
from datetime import date

import numpy as np

API = 'https://yokatlas.yok.gov.tr/api'
RAW = sys.argv[1] if len(sys.argv) > 1 else 'build/yksraw'
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'yks_data.json')
YEARS = (2024, 2025)
GUIDE_SUFFIX = {2025: '1', 2024: '2'}
TYPES = ('SAY', 'EA', 'SÖZ', 'DİL')

FIELDS = {
    'tytTrkNet': 'tyt-tur', 'tytSosNet': 'tyt-sos', 'tytMatNet': 'tyt-mat', 'tytFenNet': 'tyt-fen',
    'aytMatNet': 'ayt-mat', 'aytFizNet': 'ayt-fiz', 'aytKimNet': 'ayt-kim', 'aytBioNet': 'ayt-biy',
    'aytTdeNet': 'ayt-edb', 'aytTrh1Net': 'ayt-tar1', 'aytCog1Net': 'ayt-cog1', 'aytTrh2Net': 'ayt-tar2',
    'aytCog2Net': 'ayt-cog2', 'aytFelNet': 'ayt-fel', 'aytDinNet': 'ayt-din', 'ydtYdilNet': 'ydt-ydt',
}
KEYS = {
    'SAY': ['tyt-tur', 'tyt-sos', 'tyt-mat', 'tyt-fen', 'ayt-mat', 'ayt-fiz', 'ayt-kim', 'ayt-biy'],
    'EA': ['tyt-tur', 'tyt-sos', 'tyt-mat', 'tyt-fen', 'ayt-mat', 'ayt-edb', 'ayt-tar1', 'ayt-cog1'],
    'SÖZ': ['tyt-tur', 'tyt-sos', 'tyt-mat', 'tyt-fen', 'ayt-edb', 'ayt-tar1', 'ayt-cog1', 'ayt-tar2', 'ayt-cog2', 'ayt-fel', 'ayt-din'],
    'DİL': ['tyt-tur', 'tyt-sos', 'tyt-mat', 'tyt-fen', 'ydt-ydt'],
}

OSYM_2026 = {
    'source': 'ÖSYM, 2026-YKS Sınav Sonuçlarına İlişkin Sayısal Bilgiler (22.07.2026)',
    'url': 'https://dokuman.osym.gov.tr/pdfdokuman/2026/YKS/SB/sayisal_ykdd21072026.pdf',
    'candidates': {'TYT': 2254830, 'AYT': 1473064, 'YDT': 143264},
    'tests': {  # soru, ortalama, standart sapma (tüm adaylar)
        'tyt-tur': [40, 20.1, 8.3], 'tyt-sos': [20, 10.0, 4.0], 'tyt-mat': [40, 6.4, 7.5], 'tyt-fen': [20, 3.9, 5.0],
        'ayt-mat': [39, 7.1, 8.9], 'ayt-fiz': [14, 2.6, 3.6], 'ayt-kim': [13, 2.1, 3.6], 'ayt-biy': [13, 3.0, 3.6],
        'ayt-edb': [23, 6.5, 5.4], 'ayt-tar1': [10, 2.9, 2.9], 'ayt-cog1': [6, 1.9, 1.8], 'ayt-tar2': [11, 1.9, 2.5],
        'ayt-cog2': [11, 2.4, 2.7], 'ayt-fel': [12, 1.8, 2.2], 'ayt-din': [6, 2.0, 2.2],
    },
}

# Konu soru sıklığı grupları (RESMÎ DEĞİL – derleme, 2018–2026, 9 sınav toplamı).
# Her uygulama konusu en çok BİR gruba yazılır: aynı soru iki konuya sayılmaz.
FREQ_GROUPS = [
    ('tyt-tur', 'Paragrafta anlam', 187, ['0-paragrafta-ana-dusunce-ve-konu', '0-paragrafta-yardimci-dusunce', '0-paragrafta-anlatim-bicimleri-ve-dusuncey', '0-gorsel-tablo-grafik-okuma-beceri-temelli']),
    ('tyt-tur', 'Paragrafın yapısı', 38, ['0-paragrafta-yapi-giris-gelisme-sonuc-cuml']),
    ('tyt-tur', 'Sözcükte anlam', 34, ['0-sozcukte-anlam', '0-soz-obeklerinde-anlam-deyim-atasozu-ikil']),
    ('tyt-tur', 'Cümlede anlam', 28, ['0-cumlede-anlam', '0-cumle-yorumu-ve-kavramlar']),
    ('tyt-tur', 'Yazım kuralları', 18, ['0-yazim-kurallari']),
    ('tyt-tur', 'Noktalama işaretleri', 18, ['0-noktalama-isaretleri']),
    ('tyt-mat', 'Problemler', 101, ['0-sayi-ve-kesir-problemleri', '0-yas-problemleri', '0-yuzde-kar-zarar-problemleri', '0-karisim-problemleri', '0-hareket-problemleri', '0-isci-havuz-problemleri']),
    ('tyt-mat', 'Sayı kümeleri', 51, ['0-temel-kavramlar-ve-sayi-basamaklari', '9-sayi-kumeleri-ve-islem-ozellikleri', '9-gercek-sayilarin-islem-ozelliklerini-ceb', '0-rasyonel-sayilar-ve-ondalik-sayilar']),
    ('tyt-mat', '1. derece denklem ve eşitsizlikler', 27, ['9-dogrusal-fonksiyonlarla-denklem-ve-esits']),
    ('tyt-mat', 'Üslü sayılar', 17, ['9-gercek-sayilarin-uslu-ve-koklu-gosteriml']),
    ('tyt-mat', 'Veri', 17, ['9-tek-nicel-degiskenli-veri-dagilimlari', '9-baskalarinin-tek-nicel-degiskenli-veri-d', '10-iki-kategorik-degiskenli-veriler', '10-baskalarinin-iki-kategorik-degiskenli-ve', '0-grafik-ve-tablo-problemleri']),
    ('tyt-mat', 'Üçgende temel kavramlar', 17, ['9-ucgende-aci-ve-kenarla-ilgili-ozellikler']),
    ('tyt-fiz', 'Hareket ve kuvvet', 10, ['9-hareket-ve-hareket-turleri', '9-dogadaki-temel-kuvvetler', '10-yatay-dogrultuda-sabit-hizli-hareket', '10-ivme-ve-hiz-degisimi', '10-sabit-ivmeli-hareket-grafikleri-ve-matem']),
    ('tyt-fiz', 'Isı ve sıcaklık', 8, ['9-ic-enerji-isi-ve-sicaklik-arasindaki-ili', '9-isi-oz-isi-isi-sigasi-ve-sicaklik-farki', '9-hal-degisimi', '9-isil-denge', '9-isi-aktarim-yollari', '9-isi-iletim-hizi']),
    ('tyt-fiz', 'Elektrik akımı', 5, ['10-basit-elektrik-devreleri', '10-elektrik-akimi', '10-ohm-yasasi', '10-direnclerin-baglanmasi', '10-ureteclerin-baglanmasi']),
    ('tyt-fiz', 'Kaldırma kuvveti', 5, ['9-kaldirma-kuvveti']),
    ('tyt-kim', 'Karışımlar', 8, ['10-cozunme-sureci-ve-cozunebilirlik', '10-cozunme-olayinin-siniflandirilmasi', '10-cozunurluk-ve-etki-eden-faktorler', '10-cozeltilerin-siniflandirilmasi']),
    ('tyt-kim', 'Sıvılar', 7, ['9-sivilar-ve-ozellikleri-kaynama-buhar-bas', '9-adezyon-kohezyon-ve-yuzey-gerilimi']),
    ('tyt-kim', 'Periyodik sistem', 6, ['9-periyodik-tabloda-yer-bulma-ve-iyon-olus', '9-periyodik-ozellikler-atom-yaricapi-iyonl']),
    ('tyt-kim', 'Güçlü etkileşimler', 6, ['9-metalik-bag', '9-iyonik-bag', '9-kovalent-bag-ve-lewis-nokta-yapisi', '9-molekul-polarligi-ve-apolarligi']),
    ('tyt-biy', 'Hücre', 11, ['9-prokaryot-ve-okaryot-hucre', '9-hucre-zari-sitoplazma-ve-organeller', '9-hucre-zarindan-madde-gecisleri']),
    ('tyt-biy', 'Temel bileşikler', 7, ['9-inorganik-molekuller-su-mineraller', '9-karbohidratlar', '9-lipitler', '9-proteinler-ve-enzimler', '9-nukleik-asitler-dna-rna', '9-vitaminler']),
    ('tyt-biy', 'Canlılar âlemi', 5, ['9-siniflandirma-linne-ikili-adlandirma-kat', '9-uc-ust-alem-bakteriler-arkeler-okaryotla', '9-biyocesitlilik']),
    ('tyt-biy', 'Ekoloji', 5, ['10-ekosistemin-bilesenleri', '10-tur-ici-ve-turler-arasi-etkilesimler', '10-suksesyon-ve-populasyon-dinamikleri', '10-ekosistemde-madde-ve-enerji-akisi', '10-madde-donguleri-su-karbon-azot', '10-ekolojik-surdurulebilirlik', '10-ekolojik-ayak-izi-koruma-ve-atik-yonetim']),
    ('ayt-mat', 'Trigonometri', 39, ['11-trigonometrik-fonksiyonlar-ve-nitel-ozel', '11-trigonometrik-fonksiyonlarla-denklemler']),
    ('ayt-mat', 'Üstel ve logaritma', 21, ['11-ustel-fonksiyonlar-ve-nitel-ozellikleri', '11-ustel-fonksiyonlarin-ters-fonksiyonlari', '11-logaritmik-fonksiyonlar-ve-nitel-ozellik', '11-ustel-ve-logaritmik-fonksiyonlarla-denkl']),
    ('ayt-fiz', 'Alternatif akım ve transformatör', 9, ['11-induksiyon-akimi', '11-transformatorler']),
    ('ayt-fiz', 'Çembersel hareket', 8, ['11-cembersel-hareket']),
    ('ayt-kim', 'Sulu çözelti dengeleri', 10, ['11-suyun-otoiyonizasyonu', '11-asit-baz-teorileri', '11-asitlerin-ve-bazlarin-kuvveti', '11-ph-hesaplamalari', '11-notrallesme-ve-titrasyon', '11-cozunurluk-dengesi-ve-kcc', '11-tuzlarin-cozunurlugune-etki-eden-faktorl']),
    ('ayt-biy', 'Sinir, endokrin ve duyu', 13, ['11-duyu-reseptorleri-ve-duyu-organlari', '11-noronlar-sinyal-iletimi-ve-sinaps', '11-hayvanlarda-sinir-sistemi-farkliliklari', '11-insan-sinir-sisteminin-yapisi', '11-refleksler', '11-sinir-sistemi-ve-homeostazi', '11-endokrin-sistem-ve-homeostazi']),
    ('ayt-biy', 'Dolaşım', 9, ['11-dolasim-sistemi-ve-homeostazi']),
]


def post(path, body):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode(), headers={'Content-Type': 'application/json'})
    for i in range(4):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.load(r)
        except Exception:
            if i == 3:
                raise
            time.sleep(2 * (i + 1))


def fetch_all(path, filters, name):
    f = os.path.join(RAW, name)
    if os.path.exists(f):
        return json.load(open(f))
    out, page = [], 0
    while True:
        d = post(path, {'filters': filters, 'page': page, 'size': 1000})
        out += d['content']
        if len(out) >= d['totalElements'] or not d['content']:
            break
        page += 1
    json.dump(out, open(f, 'w'), ensure_ascii=False)
    return out


def num(v):
    try:
        x = float(str(v).replace(',', '.'))
        return x if x > 0 else None
    except (TypeError, ValueError):
        return None


def isotonic_inc(xs):
    """Artan olacak şekilde havuzlama (puan azaldıkça log-sıra artar)."""
    blocks = []
    for v in xs:
        blocks.append([v, 1])
        while len(blocks) > 1 and blocks[-2][0] / blocks[-2][1] > blocks[-1][0] / blocks[-1][1]:
            s, n = blocks.pop()
            blocks[-1][0] += s
            blocks[-1][1] += n
    out = []
    for s, n in blocks:
        out += [s / n] * n
    return out


def rank_curve(pairs):
    pairs = sorted(pairs, key=lambda p: -p[0])
    s = np.array([p[0] for p in pairs])
    lr = np.array(isotonic_inc([math.log(p[1]) for p in pairs]))
    out = []
    for g in np.arange(math.floor(s.max()), math.ceil(s.min()) - 1, -2.0):
        m = np.abs(s - g) <= 3
        if m.sum() == 0:
            continue
        out.append([round(float(g), 1), int(round(math.exp(float(np.median(lr[m])))))])
    for i in range(1, len(out)):
        out[i][1] = max(out[i][1], out[i - 1][1] + 1)
    return out


def interp_rank(curve, score):
    if score >= curve[0][0]:
        a, b = curve[0], curve[1]
    elif score <= curve[-1][0]:
        a, b = curve[-2], curve[-1]
    else:
        for i in range(len(curve) - 1):
            a, b = curve[i], curve[i + 1]
            if a[0] >= score >= b[0]:
                break
    t = (a[0] - score) / (a[0] - b[0])
    return max(1.0, math.exp(math.log(a[1]) + (math.log(b[1]) - math.log(a[1])) * t))


def rows_of(raw, t, y, guide):
    keys, suf, rows = KEYS[t], GUIDE_SUFFIX[y], []
    for x in raw:
        taban, obp, k = num(x.get('tabanPuan')), num(x.get('obp')), num(x.get('katsayi'))
        nets = {FIELDS[f]: float(str(x.get(f) or 0).replace(',', '.')) for f in FIELDS if f in x}
        if not taban or not obp or k != 0.12 or any(kk not in nets for kk in keys):
            continue
        g = guide.get((t, x['kilavuzKodu']))
        rank = num(g.get('basariSirasi' + suf)) if g else None
        gp = num(g.get('minPuan' + suf)) if g else None
        if rank and (not gp or abs(gp - taban) > 0.02):
            rank = None
        rows.append({'taban': taban, 'obp': obp, 'nets': nets, 'rank': rank,
                     'uni': x.get('universiteAdi', ''), 'prog': x.get('birimAdi', '')})
    return rows


def main():
    os.makedirs(RAW, exist_ok=True)
    guide = {}
    for t in TYPES:
        for x in fetch_all('/tercih-kilavuz/search', {'puanTuru': t}, f'kilavuz_{t}.json'):
            guide[(t, x['kilavuzKodu'])] = x
    out = {
        'version': 1,
        'fetched': date.today().isoformat(),
        'sources': {
            'nets': 'YÖK Atlas – Net Sihirbazı: yerleşen son adayın netleri, OBP ve taban puanı (resmî)',
            'ranks': 'YÖK Atlas – Tercih Kılavuzu: programların en küçük puanı ve başarı sırası (resmî)',
            'osym': OSYM_2026['source'] + ' (resmî)',
            'topics': 'Resmî değil – derleme: 2018–2026 YKS soruları, konu sınıflandırması ertansinansahin.com (paylaştığın PDF raporu)',
        },
        'osym2026': OSYM_2026,
        'types': {},
    }
    for t in TYPES:
        keys = KEYS[t]
        td = {'keys': keys, 'years': {}}
        models = {}
        for y in YEARS:
            suf = GUIDE_SUFFIX[y]
            rows = rows_of(fetch_all('/netler/search', {'puanTuru': t, 'yil': y}, f'netler_{t}_{y}.json'), t, y, guide)
            Y = np.array([r['taban'] - 0.12 * r['obp'] for r in rows])
            X = np.array([[1.0] + [r['nets'][k] for k in keys] for r in rows])
            b, *_ = np.linalg.lstsq(X, Y, rcond=None)
            e = Y - X @ b
            pairs = [(num(g.get('minPuan' + suf)), num(g.get('basariSirasi' + suf))) for (tt, _), g in guide.items() if tt == t]
            pairs = [p for p in pairs if p[0] and p[1]]
            curve = rank_curve(pairs)
            rel = [abs(interp_rank(curve, p[0]) / p[1] - 1) for p in pairs if p[1] >= 1000]
            ranked = [r for r in rows if r['rank']]
            bands = []
            edges = [10 ** (2 + i * 0.125) for i in range(34)]
            for lo, hi in zip(edges, edges[1:]):
                bb = [r for r in ranked if lo <= r['rank'] < hi]
                if len(bb) < 5:
                    continue
                bands.append({
                    'rank': int(round(float(np.median([r['rank'] for r in bb])))),
                    'n': len(bb),
                    'obp': round(float(np.median([r['obp'] for r in bb])), 1),
                    'score': round(float(np.median([r['taban'] for r in bb])), 2),
                    'nets': {k: round(float(np.median([r['nets'][k] for r in bb])), 2) for k in keys},
                })
            models[y] = (b, curve)
            yd = {
                'n': len(rows),
                'b': {'c': round(float(b[0]), 4), **{k: round(float(v), 4) for k, v in zip(keys, b[1:])}},
                'mae': round(float(np.mean(np.abs(e))), 3),
                'p95': round(float(np.percentile(np.abs(e), 95)), 3),
                'r2': round(float(1 - e.var() / Y.var()), 5),
                'curveN': len(pairs),
                'curveErr': round(float(np.median(rel)) * 100, 2) if rel else None,
                'curve': curve,
                'bands': bands,
            }
            if t == 'SAY':
                pick = []
                for target in (5000, 20000, 50000, 100000, 200000, 400000):
                    c = min(ranked, key=lambda r: abs(math.log(r['rank'] / target)))
                    pick.append({'uni': c['uni'], 'prog': c['prog'], 'nets': c['nets'], 'obp': c['obp'],
                                 'score': c['taban'], 'rank': int(c['rank'])})
                yd['checks'] = pick
            td['years'][str(y)] = yd
        if t == 'SAY':
            b24, c24 = models[2024]
            errs, rerrs = [], []
            for r in rows_of(fetch_all('/netler/search', {'puanTuru': t, 'yil': 2025}, f'netler_{t}_2025.json'), t, 2025, guide):
                pred = b24[0] + sum(bb * r['nets'][k] for bb, k in zip(b24[1:], keys)) + 0.12 * r['obp']
                errs.append(pred - r['taban'])
                if r['rank'] and r['rank'] >= 1000:
                    rerrs.append(interp_rank(c24, pred) / r['rank'] - 1)
            td['backtest'] = {
                'label': '2024 verisiyle kurulan model, 2025 programlarının puanını ve sırasını tahmin etti',
                'n': len(errs),
                'scoreMeanErr': round(float(np.mean(errs)), 2),
                'scoreMAE': round(float(np.mean(np.abs(errs))), 2),
                'rankMedianAbsPct': round(float(np.median(np.abs(rerrs))) * 100, 1),
                'rankP90AbsPct': round(float(np.percentile(np.abs(rerrs), 90)) * 100, 1),
                'rankMedianPct': round(float(np.median(rerrs)) * 100, 1),
            }
        out['types'][t] = td
        print(t, {y: (td['years'][str(y)]['n'], td['years'][str(y)]['mae'], td['years'][str(y)]['r2'], td['years'][str(y)]['curveErr']) for y in YEARS}, td.get('backtest'))
    out['topicFreq'] = {
        'label': 'Resmî değil – derleme (2018–2026, 9 sınav)',
        'exams': 9,
        'groups': [{'subject': s, 'name': n, 'total': c, 'topics': [f'{s}-{t}' for t in ts]} for s, n, c, ts in FREQ_GROUPS],
    }
    with open(OUT, 'w') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    print('yazıldı', os.path.normpath(OUT), os.path.getsize(OUT))


if __name__ == '__main__':
    main()
