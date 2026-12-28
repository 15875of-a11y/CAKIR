# -*- coding: utf-8 -*-
"""ÇAKIR: Maarif konularına 2018–2026 YKS çıkmış soru sayılarını eşler.

Girdi : tool/yks_konu_dagilimi.json
        rp = rehberpanda.com (her soru tek tek sınıflandırılmış, 2018–2026, 9 sınav)
        u  = unirehberi.com (Din ve AYT Felsefe grubu için; rp'de yok)
Çıktı : assets/topic_weights.json

Kural: Bir ünitenin yıllık sorusu, o üniteye eşlenen Maarif konularına ağırlıkla bölünür.
Eşlenmeyen klasik üniteler (ör. 12. sınıf limit/türev) müfredatta henüz olmayan kısım olarak kalır.
Ağırlıklar ünite içi paydır (hangi alt konunun ne kadar sorulduğu kaynakta ayrı verilmediği yerde).
Sayılar uydurma değil; bölme oranı (w) ve ünite payı (FRAC) bu dosyada açıkça yazılı.
"""
import json, os, re, unicodedata
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = json.load(open(os.path.join(ROOT, 'tool/yks_konu_dagilimi.json')))
CUR = json.load(open(os.path.join(ROOT, 'assets/curriculum.json')))
YEARS = [2026, 2025, 2024, 2023, 2022, 2021, 2020, 2019, 2018]

SRCNAME = {
    'tyt-turkce': 'TYT Türkçe', 'tyt-matematik': 'TYT Matematik', 'tyt-geometri': 'TYT Geometri',
    'tyt-fizik': 'TYT Fizik', 'tyt-kimya': 'TYT Kimya', 'tyt-biyoloji': 'TYT Biyoloji',
    'tyt-tarih': 'TYT Tarih', 'tyt-cografya': 'TYT Coğrafya', 'tyt-felsefe': 'TYT Felsefe',
    'ayt-matematik': 'AYT Matematik', 'ayt-geometri': 'AYT Geometri', 'ayt-fizik': 'AYT Fizik',
    'ayt-kimya': 'AYT Kimya', 'ayt-biyoloji': 'AYT Biyoloji', 'ayt-edebiyat': 'AYT Edebiyat',
    'ayt-tarih': 'AYT Tarih', 'ayt-cografya': 'AYT Coğrafya', 'u:ayt-felsefe': 'AYT Felsefe Grubu',
    'u:ayt-din': 'AYT Din', 'u:tyt-din': 'TYT Din', 'u:ayt-biyoloji': 'AYT Biyoloji',
    'u:tyt-turkce': 'TYT Türkçe', 'ayt-felsefe': 'AYT Felsefe Grubu',
}


def unit(src, name):
    if src.startswith('u:'):
        return D['u'][src[2:]][name]
    return D['rp'][src][name]


# Klasik ünitenin yalnız bir kısmı Maarif 9–11'de (kalanı 12. sınıf). Ünitenin bu konulara düşen payı:
FRAC = {
    ('ayt-biyoloji', 'Bitki biyolojisi'): .30,  # yalnız bitkisel hormon / tepki kısmı
}

# Not türleri: moved = Maarif'te sınıfı değişti, new = klasik müfredatta yok (geçmiş YKS sorusu yok)
MOVED = 'moved'
NEW = 'new'

# (konu adı, [(kaynak, ünite, ağırlık), ...], {ek})
# ek: n = not, k = tür, dep = [(kaynak, ünite)] bu konuya dayanan üniteler
M = {}

TT, TM, TG = 'tyt-turkce', 'tyt-matematik', 'tyt-geometri'
TF, TK, TB = 'tyt-fizik', 'tyt-kimya', 'tyt-biyoloji'
TH, TC, TFE, TD = 'tyt-tarih', 'tyt-cografya', 'tyt-felsefe', 'u:tyt-din'
AM, AG, AF, AK, AB = 'ayt-matematik', 'ayt-geometri', 'ayt-fizik', 'ayt-kimya', 'ayt-biyoloji'
AE, AH, AC, AFE, AD = 'ayt-edebiyat', 'ayt-tarih', 'ayt-cografya', 'u:ayt-felsefe', 'u:ayt-din'

PARAGRAF = [(TT, 'Paragrafta yardımcı düşünce'), (TT, 'Paragrafta konu ve ana düşünce'), (TT, 'Paragrafın yapısı')]
TYT_PROB = [(TM, 'Sayı ve kesir problemleri'), (TM, 'Rutin olmayan problemler'), (TM, 'Yüzde, kâr-zarar ve karışım problemleri'),
            (TM, 'Hareket ve işçi problemleri'), (TM, 'Yaş problemleri')]
TYT_GEO = [(TG, 'Üçgenler'), (TG, 'Çokgenler ve dörtgenler'), (TG, 'Katı cisimler')]
AYT_ANALIZ = [(AM, 'Fonksiyonlar'), (AM, 'Limit ve süreklilik'), (AM, 'Türev'), (AM, 'İntegral')]
AYT_MEKANIK = [(AF, 'Atışlar'), (AF, 'Düzgün çembersel hareket'), (AF, 'İtme ve momentum'), (AF, 'Enerji ve hareket'),
               (AF, 'Basit harmonik hareket'), (AF, 'Kütle çekim ve Kepler yasaları'), (AF, 'Dönerek öteleme ve açısal momentum'),
               (AF, 'Tork ve denge')]
KIM_HESAP = [(AK, 'Gazlar'), (AK, 'Sıvı çözeltiler ve çözünürlük'), (AK, 'Kimyasal tepkimelerde enerji'),
             (AK, 'Kimyasal tepkimelerde hız'), (AK, 'Kimyasal denge'), (TK, 'Kimyanın temel kanunları ve hesaplamalar')]

M['tyt-tur'] = [
    ('Sözcükte Anlam', [(TT, 'Sözcükte ve söz öbeğinde anlam', 2)], {'dep': PARAGRAF}),
    ('Söz Öbeklerinde Anlam (Deyim, Atasözü, İkileme)', [(TT, 'Sözcükte ve söz öbeğinde anlam', 1)], {}),
    ('Cümlede Anlam', [(TT, 'Cümlede anlam', 2)], {'dep': PARAGRAF}),
    ('Cümle Yorumu ve Kavramlar', [(TT, 'Cümlede anlam', 1)], {}),
    ('Paragrafta Anlatım Biçimleri ve Düşünceyi Geliştirme Yolları', [(TT, 'Paragrafta anlatım', 1)], {}),
    ('Paragrafta Yapı (Giriş, Gelişme, Sonuç; Cümle Ekleme-Çıkarma)', [(TT, 'Paragrafın yapısı', 1)], {}),
    ('Paragrafta Ana Düşünce ve Konu', [(TT, 'Paragrafta konu ve ana düşünce', 1)], {}),
    ('Paragrafta Yardımcı Düşünce', [(TT, 'Paragrafta yardımcı düşünce', 1)], {}),
    ('Görsel / Tablo / Grafik Okuma (Beceri Temelli)', [], {
        'n': 'Kaynakta ayrı sınıflanmıyor: görselli/tablolu sorular "yardımcı düşünce" sorularının içinde sayılıyor. Maarif bu beceriyi öne çıkarıyor.',
        'dep': [(TT, 'Paragrafta yardımcı düşünce')]}),
    ('Ses Bilgisi (Ses Olayları)', [(TT, 'Ses olayları', 1)], {}),
    ('Yazım Kuralları', [(TT, 'Yazım kuralları', 1)], {}),
    ('Noktalama İşaretleri', [(TT, 'Noktalama işaretleri', 1)], {}),
    ('Sözcük Yapısı (Kök, Gövde, Ek)', [(TT, 'Ekler ve sözcükte yapı', 1)], {}),
    ('İsimler ve İsim Tamlamaları', [(TT, 'Tamlamalar', 1)], {}),
    ('Sıfatlar', [(TT, 'Sözcük türleri', 1)], {}),
    ('Zamirler', [(TT, 'Sözcük türleri', 1)], {}),
    ('Zarflar', [(TT, 'Sözcük türleri', 1)], {}),
    ('Edat, Bağlaç, Ünlem', [(TT, 'Sözcük türleri', 1)], {}),
    ('Fiillerde Kip, Kişi ve Ek Fiil', [(TT, 'Sözcük türleri', 1)], {}),
    ('Fiilimsiler', [(TT, 'Fiilimsiler', 1)], {}),
    ('Fiilde Çatı', [], {'n': '2018–2026 TYT\'de çatı sorusu çıkmadı.'}),
    ('Cümlenin Ögeleri', [(TT, 'Cümlenin ögeleri', 1)], {}),
    ('Cümle Türleri', [(TT, 'Cümle türleri', 1)], {}),
    ('Anlatım Bozuklukları', [('u:tyt-turkce', 'Anlatım Bozukluğu', 1)], {'n': '2018\'den sonra sorulmadı (unirehberi).'}),
]

M['tyt-mat'] = [
    ('Temel Kavramlar ve Sayı Basamakları', [(TM, 'Sayılar', 3.7)], {'dep': TYT_PROB}),
    ('Bölme ve Bölünebilme', [(TM, 'Sayılar', .6)], {}),
    ('EBOB – EKOK', [(TM, 'Sayılar', .1)], {}),
    ('Rasyonel Sayılar ve Ondalık Sayılar', [(TM, 'Kesir ve ondalık sayılar', 1)], {'dep': TYT_PROB}),
    ('Oran – Orantı', [(TM, 'Oran-orantı', 1)], {'dep': TYT_PROB}),
    ('Sayı ve Kesir Problemleri', [(TM, 'Sayı ve kesir problemleri', 1)], {}),
    ('Yaş Problemleri', [(TM, 'Yaş problemleri', 1)], {}),
    ('Yüzde, Kâr – Zarar Problemleri', [(TM, 'Yüzde, kâr-zarar ve karışım problemleri', 2)], {}),
    ('Karışım Problemleri', [(TM, 'Yüzde, kâr-zarar ve karışım problemleri', 1)], {}),
    ('Hareket Problemleri', [(TM, 'Hareket ve işçi problemleri', 1.5)], {}),
    ('İşçi – Havuz Problemleri', [(TM, 'Hareket ve işçi problemleri', 1)], {}),
    ('Grafik ve Tablo Problemleri', [(TM, 'Veri ve istatistik', 1)], {}),
    ('Mantıksal Muhakeme Problemleri', [(TM, 'Rutin olmayan problemler', 1)], {}),
    ('Gerçek Sayıların Üslü ve Köklü Gösterimleri ile Yapılan İşlemler', [(TM, 'Üslü ve köklü sayılar', 1)], {}),
    ('Gerçek Sayı Aralıkları ve Küme Sembolleri', [(TM, 'Kümeler', 1), (TM, 'Basit eşitsizlikler ve mutlak değer', .5)], {}),
    ('Sayı Kümeleri ve İşlem Özellikleri', [(TM, 'Sayılar', .3)], {}),
    ('Gerçek Sayıların İşlem Özelliklerini Cebirsel Olarak İfade Etme', [(TM, 'Denklem, polinom, çarpanlara ayırma', 1)], {'dep': TYT_PROB}),
    ('Doğrusal Fonksiyonlar ve Nitel Özellikleri', [(TM, 'Fonksiyonlar', 1)], {}),
    ('Mutlak Değer Fonksiyonu ve Nitel Özellikleri', [(TM, 'Basit eşitsizlikler ve mutlak değer', 1)], {}),
    ('Doğrusal Fonksiyonlarla Denklem ve Eşitsizlikler İçeren Problemler', [(TM, 'Basit eşitsizlikler ve mutlak değer', 1), (TM, 'Denklem, polinom, çarpanlara ayırma', 1)], {}),
    ('Üçgende Açı ve Kenarla İlgili Özellikler ve Bu Özellikler Arasındaki İlişkiler', [(TG, 'Doğruda ve üçgende açı', 1), (TG, 'Üçgenler', 1)], {'dep': TYT_GEO}),
    ('Geometrik Dönüşümler', [(AG, 'Dönüşümler', 1)], {'k': MOVED, 'n': 'Klasikte AYT geometrideydi (yılda ~0,9). Maarif\'te 9. sınıfa indi.'}),
    ('Eşlik ve Benzerlik Koşulları', [(TG, 'Üçgenler', 1)], {}),
    ('Benzer Üçgenler Oluşturma', [(TG, 'Üçgenler', .3)], {}),
    ('Tales, Öklid ve Pisagor Teoremleri', [(TG, 'Üçgenler', 1)], {'dep': TYT_GEO}),
    ('Eşlik ve Benzerlik Problemleri', [(TG, 'Üçgenler', .7)], {}),
    ('Algoritma Temelli Problemler', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; ayrı sınıflanmıyor. Benzerleri "rutin olmayan problemler" içinde.',
                                         'dep': [(TM, 'Rutin olmayan problemler')]}),
    ('Mantık Bağlaçları ve Niceleyiciler', [(TM, 'Mantık', 2)], {}),
    ('Mantık Bağlaçları ve Niceleyicilerin Algoritmik Problemlerde Kullanımı', [(TM, 'Mantık', 1)], {}),
    ('Tek Nicel Değişkenli Veri Dağılımları', [(TM, 'Veri ve istatistik', 1)], {}),
    ('Başkalarının Tek Nicel Değişkenli Veri Dağılımlarını İnceleme', [(TM, 'Veri ve istatistik', .5)], {}),
    ('Deneysel Olasılık', [(TM, 'Olasılık', 1)], {}),
    ('Teorik Olasılık', [(TM, 'Olasılık', 2)], {}),
    ('Dik Üçgende Trigonometrik Oranlar ve Trigonometrik Özdeşlikler', [(TG, 'Üçgenler', .5)], {'dep': [(AM, 'Trigonometri')]}),
    ('Üçgende Yardımcı Elemanlar', [(TG, 'Üçgenler', .7)], {}),
    ('Üçgenin Alanı', [(TG, 'Üçgenler', 1)], {}),
    ('Sinüs ve Kosinüs Teoremleri', [(AG, 'Üçgenler', 1)], {'n': 'Klasikte AYT geometride soruluyordu.'}),
    ('İki Kategorik Değişkenli Veriler', [(TM, 'Veri ve istatistik', 1)], {}),
    ('Başkalarının İki Kategorik Değişkenli Verileri İnceleme', [(TM, 'Veri ve istatistik', .5)], {}),
    ('Bir Doğal Sayının Asal Çarpanları, Bölenleri', [(TM, 'Sayılar', .2)], {}),
    ('En Büyük Ortak Bölen, En Küçük Ortak Kat', [(TM, 'Sayılar', .1)], {}),
    ('Bölünebilme', [(TM, 'Sayılar', .3)], {}),
    ('Gerçek Sayılarda Fonksiyon Olma Şartları', [(TM, 'Fonksiyonlar', 1)], {'dep': AYT_ANALIZ}),
    ('Karesel Fonksiyon ve Nitel Özellikleri', [(AM, 'Parabol', 1)], {'k': MOVED, 'n': 'Parabol klasikte AYT konusuydu.',
                                                                  'dep': [(AM, 'İkinci dereceden denklemler')]}),
    ('Karekök Fonksiyonu ve Nitel Özellikleri', [(TM, 'Fonksiyonlar', .3)], {}),
    ('Rasyonel Fonksiyon ve Nitel Özellikleri', [(TM, 'Fonksiyonlar', .3)], {}),
    ('Doğrusal, Karesel, Karekök ve Rasyonel Fonksiyonların Ters Fonksiyonları', [(TM, 'Fonksiyonlar', .5)], {}),
    ('Fonksiyonlarla Denklem ve Eşitsizlikler İçeren Problemler', [(TM, 'Fonksiyonlar', .5)], {}),
    ('Sayma Stratejileri', [(TM, 'Sayma, permütasyon ve kombinasyon', 1)], {}),
    ('Cebirsel ve Fonksiyonel İşlemlerin Algoritmik Yapısı', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de karşılığı yok.'}),
    ('Dik Koordinat Sisteminde Noktanın Analitik İncelenmesi', [(TG, 'Koordinat düzlemi', 1)], {'dep': [(AG, 'Doğrunun analitiği')]}),
    ('Dik Koordinat Sisteminde Doğrunun Analitik İncelenmesi', [(TG, 'Koordinat düzlemi', 1)], {'dep': [(AG, 'Doğrunun analitiği'), (AG, 'Çemberin analitiği')]}),
    ('Koşullu Olasılık', [(TM, 'Olasılık', .5)], {}),
    ('Bayes Teoremi', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; 2018–2026 YKS\'de sorulmadı.'}),
]

M['tyt-fiz'] = [
    ('Fizik Bilimi', [(TF, 'Fizik bilimine giriş', 1)], {}),
    ('Fizik Biliminin Alt Dalları', [(TF, 'Fizik bilimine giriş', 1)], {}),
    ('Fizik Bilimine Yön Verenler', [(TF, 'Fizik bilimine giriş', .5)], {}),
    ('Fizik Bilimi İle İlgili Kariyer Keşfi', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; YKS\'de karşılığı yok.'}),
    ('Temel ve Türetilmiş Nicelikler', [(TF, 'Fizik bilimine giriş', 1)], {}),
    ('Skaler ve Vektörel Nicelikler', [(TF, 'Fizik bilimine giriş', .5)], {}),
    ('Vektörler', [(AF, 'Vektörler', 1)], {'k': MOVED, 'n': 'Klasikte AYT\'deydi.', 'dep': AYT_MEKANIK}),
    ('Doğadaki Temel Kuvvetler', [(TF, 'Hareket ve kuvvet', .5)], {}),
    ('Hareket ve Hareket Türleri', [(TF, 'Hareket ve kuvvet', 1)], {}),
    ('Basınç', [(TF, 'Basınç ve kaldırma kuvveti', 1)], {}),
    ('Sıvılarda Basınç', [(TF, 'Basınç ve kaldırma kuvveti', 1)], {}),
    ('Açık Hava Basıncı', [(TF, 'Basınç ve kaldırma kuvveti', .5)], {}),
    ('Kaldırma Kuvveti', [(TF, 'Basınç ve kaldırma kuvveti', 1.5)], {}),
    ('Bernoulli İlkesi', [(TF, 'Basınç ve kaldırma kuvveti', .3)], {}),
    ('İç Enerji, Isı ve Sıcaklık Arasındaki İlişki', [(TF, 'Isı, sıcaklık ve genleşme', .5)], {}),
    ('Isı, Öz Isı, Isı Sığası ve Sıcaklık Farkı Arasındaki İlişki', [(TF, 'Isı, sıcaklık ve genleşme', 1.5)], {}),
    ('Hâl Değişimi', [(TF, 'Isı, sıcaklık ve genleşme', 1)], {}),
    ('Isıl Denge', [(TF, 'Isı, sıcaklık ve genleşme', 1)], {}),
    ('Isı Aktarım Yolları', [(TF, 'Isı, sıcaklık ve genleşme', .5)], {}),
    ('Isı İletim Hızı', [(TF, 'Isı, sıcaklık ve genleşme', .3)], {}),
    ('Yatay Doğrultuda Sabit Hızlı Hareket', [(TF, 'Hareket ve kuvvet', 1)], {}),
    ('İvme ve Hız Değişimi', [(TF, 'Hareket ve kuvvet', 1)], {}),
    ('Sabit İvmeli Hareket Grafikleri ve Matematiksel Modeller', [(TF, 'Hareket ve kuvvet', 1.5), (AF, 'Sabit ivmeli hareket', 1)], {'dep': [(AF, 'Atışlar')]}),
    ('İş, Enerji ve Güç', [(TF, 'İş, güç ve enerji', 1)], {'dep': [(AF, 'Enerji ve hareket')]}),
    ('Enerji Biçimleri', [(TF, 'İş, güç ve enerji', .3)], {}),
    ('Mekanik Enerji', [(TF, 'İş, güç ve enerji', 1)], {}),
    ('Enerji Kaynakları', [(TF, 'İş, güç ve enerji', .3)], {}),
    ('Basit Elektrik Devreleri', [(TF, 'Elektrik akımı ve manyetizma', .5)], {}),
    ('Elektrik Akımı', [(TF, 'Elektrik akımı ve manyetizma', .5)], {}),
    ('Ohm Yasası', [(TF, 'Elektrik akımı ve manyetizma', 1)], {}),
    ('Dirençlerin Bağlanması', [(TF, 'Elektrik akımı ve manyetizma', 1.5)], {}),
    ('Üreteçlerin Bağlanması', [(TF, 'Elektrik akımı ve manyetizma', .5)], {}),
    ('Elektrik Akımının Oluşturabileceği Tehlikelere Karşı Alınması Gereken Önlemler', [(TF, 'Elektrik akımı ve manyetizma', .1)], {}),
    ('Topraklamanın Önemi', [(TF, 'Elektrik akımı ve manyetizma', .1)], {}),
    ('Periyodik Hareketler', [(TF, 'Dalgalar', .5)], {}),
    ('Dalgaların Temel Kavramları', [(TF, 'Dalgalar', 1)], {}),
    ('Dalgaların Sınıflandırılması', [(TF, 'Dalgalar', .5)], {}),
    ('Dalgaların Yayılma Süratini Etkileyen Etmenler', [(TF, 'Dalgalar', .7)], {}),
    ('Su Dalgalarında Yansıma ve Kırılma', [(TF, 'Dalgalar', 1)], {}),
    ('Rezonans ve Deprem', [(TF, 'Dalgalar', .3)], {}),
]

M['tyt-kim'] = [
    ('Kimya Hayattır: Günlük Hayatta Kimya', [(TK, 'Kimya bilimi', 1)], {}),
    ('Kimyasal Maddelerin Kullanımı ve Güvenlik', [(TK, 'Kimya bilimi', 1)], {}),
    ('Kimyanın Alt Disiplinleri ve Kariyer', [(TK, 'Kimya bilimi', .5)], {}),
    ('Atom Teorileri (Bohr, Modern Atom Teorisi) ve Atomun Yapısı', [(TK, 'Atom ve periyodik sistem', 1), (AK, 'Modern atom teorisi', .5)], {}),
    ('Atom Orbitalleri ve Elektron Dizilimi', [(AK, 'Modern atom teorisi', 2)], {'k': MOVED, 'n': 'Klasikte AYT (modern atom teorisi) konusuydu; Maarif\'te 9. sınıfa indi.'}),
    ('Periyodik Tabloda Yer Bulma ve İyon Oluşumu', [(TK, 'Atom ve periyodik sistem', 1)], {}),
    ('Periyodik Özellikler (Atom Yarıçapı, İyonlaşma Enerjisi, Elektronegatiflik)', [(TK, 'Atom ve periyodik sistem', 1), (AK, 'Modern atom teorisi', 1)], {}),
    ('Metalik Bağ', [(TK, 'Kimyasal türler arası etkileşimler', .5)], {}),
    ('İyonik Bağ', [(TK, 'Kimyasal türler arası etkileşimler', 1)], {}),
    ('Kovalent Bağ ve Lewis Nokta Yapısı', [(TK, 'Kimyasal türler arası etkileşimler', 1)], {}),
    ('Molekül Polarlığı ve Apolarlığı', [(TK, 'Kimyasal türler arası etkileşimler', 1)], {}),
    ('Bileşiklerin Adlandırılması', [(TK, 'Kimyasal türler arası etkileşimler', .5)], {}),
    ('Moleküller Arası Etkileşimler', [(TK, 'Kimyasal türler arası etkileşimler', 1.5)], {'dep': [(AK, 'Sıvı çözeltiler ve çözünürlük')]}),
    ('Katılar ve Özellikleri (Amorf ve Kristal)', [(TK, 'Maddenin hâlleri', .7)], {}),
    ('Sıvılar ve Özellikleri (Kaynama, Buhar Basıncı, Viskozite)', [(TK, 'Maddenin hâlleri', 1)], {}),
    ('Adezyon, Kohezyon ve Yüzey Gerilimi', [(TK, 'Maddenin hâlleri', .5)], {}),
    ('Metal Nanoparçacıklar', [(TK, 'Kimya her yerde', .5)], {'n': 'Maarif\'le öne çıkan konu; geçmişte "kimya her yerde" içinde çok az soru.'}),
    ('Metal, Alaşım ve Nanoparçacıkların Çevresel Etkileri', [(TK, 'Kimya her yerde', .5)], {}),
    ('Yeşil Kimyanın Atık Önleme İlkesi', [(TK, 'Kimya her yerde', .5)], {'n': 'Maarif\'le gelen vurgu; geçmiş YKS\'de neredeyse yok.'}),
    ('Kimyasal Değişimin Göstergeleri', [(TK, 'Kimyanın temel kanunları ve hesaplamalar', .3)], {}),
    ('Kimyasal Tepkimelerin Oluşumu ve Türleri', [(TK, 'Kimyanın temel kanunları ve hesaplamalar', 1)], {}),
    ('Mol Kavramı', [(TK, 'Kimyanın temel kanunları ve hesaplamalar', 1)], {'dep': KIM_HESAP}),
    ('Tepkime Denklemlerinin Denkleştirilmesi', [(TK, 'Kimyanın temel kanunları ve hesaplamalar', .5)], {}),
    ('Kimyasal (Stokiyometrik) Hesaplamalar', [(TK, 'Kimyanın temel kanunları ve hesaplamalar', 1.5)], {'dep': KIM_HESAP}),
    ('Gazların Özellikleri ve Kinetik Moleküler Teori', [(AK, 'Gazlar', 1)], {'k': MOVED, 'n': 'Gazlar klasikte AYT konusuydu; Maarif\'te 10. sınıfa indi.'}),
    ('Gaz Yasaları ve İdeal Gaz Yasası', [(AK, 'Gazlar', 2)], {'k': MOVED, 'n': 'Gazlar klasikte AYT konusuydu; Maarif\'te 10. sınıfa indi.'}),
    ('Graham Difüzyon ve Efüzyon Yasası', [(AK, 'Gazlar', .5)], {'k': MOVED}),
    ('Çözünme Süreci ve Çözünebilirlik', [(TK, 'Karışımlar', 1)], {}),
    ('Çözünme Olayının Sınıflandırılması', [(TK, 'Karışımlar', .5)], {}),
    ('Çözünürlük ve Etki Eden Faktörler', [(TK, 'Karışımlar', 1)], {}),
    ('Çözeltilerin Sınıflandırılması', [(TK, 'Karışımlar', .7)], {}),
    ('Derişim Birimleri (Molarite, ppm)', [(AK, 'Sıvı çözeltiler ve çözünürlük', 1.5)], {'k': MOVED, 'n': 'Klasikte AYT (sıvı çözeltiler) konusuydu.'}),
    ('Koligatif Özellikler (Kaynama Noktası Yükselmesi, Donma Noktası Düşmesi)', [(AK, 'Sıvı çözeltiler ve çözünürlük', 1)], {'k': MOVED, 'n': 'Klasikte AYT konusuydu.'}),
    ('Makro ve Mikro Ölçekli Deneyler', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; ayrı YKS sorusu yok.'}),
    ('Atmosferdeki Tepkimeler ve Küresel Sorunlar', [(TK, 'Kimya her yerde', 1)], {}),
]

M['tyt-biy'] = [
    ('Biyolojinin Önemi ve Dönüm Noktaları', [(TB, 'Canlıların ortak özellikleri', .3)], {}),
    ('Bilimin Doğası ve Bilimsel Araştırma', [(TB, 'Canlıların ortak özellikleri', .5)], {}),
    ('Bilim Etiği', [(TB, 'Canlıların ortak özellikleri', .2)], {}),
    ('Canlıların Ortak Özellikleri', [(TB, 'Canlıların ortak özellikleri', 1)], {}),
    ('İnorganik Moleküller (Su, Mineraller)', [(TB, 'Canlıların yapısındaki bileşikler', .7)], {}),
    ('Karbohidratlar', [(TB, 'Canlıların yapısındaki bileşikler', 1)], {}),
    ('Lipitler', [(TB, 'Canlıların yapısındaki bileşikler', .8)], {}),
    ('Proteinler ve Enzimler', [(TB, 'Canlıların yapısındaki bileşikler', 1.3)], {'dep': [(AB, 'Genden proteine')]}),
    ('Nükleik Asitler (DNA, RNA)', [(TB, 'Canlıların yapısındaki bileşikler', 1)], {'dep': [(AB, 'Genden proteine'), (TB, 'Kalıtım')]}),
    ('Vitaminler', [(TB, 'Canlıların yapısındaki bileşikler', .4)], {}),
    ('Prokaryot ve Ökaryot Hücre', [(TB, 'Hücre', 1)], {}),
    ('Hücre Zarı, Sitoplazma ve Organeller', [(TB, 'Hücre', 1.5)], {}),
    ('Hücre Zarından Madde Geçişleri', [(TB, 'Hücre', 1)], {}),
    ('Sınıflandırma (Linne, İkili Adlandırma, Kategoriler)', [(TB, 'Canlılar dünyası', 1)], {}),
    ('Üç Üst Âlem: Bakteriler, Arkeler, Ökaryotlar', [(TB, 'Canlılar dünyası', 1.2)], {}),
    ('Biyoçeşitlilik', [(TB, 'Canlılar dünyası', .5)], {}),
    ('Canlılık İçin Enerji ve ATP', [('u:ayt-biyoloji', 'Canlılık ve Enerji', 1)], {'k': MOVED, 'n': 'Klasikte AYT (12. sınıf) konusuydu; Maarif\'te 10. sınıfa indi.',
                                                                            'dep': [(AB, 'Hücresel solunum'), (AB, 'Fotosentez ve kemosentez')]}),
    ('Fotosentez', [(AB, 'Fotosentez ve kemosentez', 2)], {'k': MOVED, 'n': 'Klasikte AYT konusuydu; Maarif\'te 10. sınıfa indi.'}),
    ('Kemosentez', [(AB, 'Fotosentez ve kemosentez', 1)], {'k': MOVED}),
    ('Sindirim ve Sindirim Yapıları', [(AB, 'Sindirim sistemi', .5)], {'k': MOVED, 'n': 'Sindirim sistemi klasikte AYT konusuydu.'}),
    ('İnsanda Sindirim, Emilim ve Taşınma', [(AB, 'Sindirim sistemi', 1)], {'k': MOVED, 'n': 'Sindirim sistemi klasikte AYT konusuydu.'}),
    ('Hücresel Solunum', [(AB, 'Hücresel solunum', 2)], {'k': MOVED, 'n': 'Klasikte AYT konusuydu; Maarif\'te 10. sınıfa indi.'}),
    ('Besinlerin Solunuma Katılma Yolları', [(AB, 'Hücresel solunum', .5)], {'k': MOVED}),
    ('Fermantasyon', [(AB, 'Hücresel solunum', 1)], {'k': MOVED}),
    ('Enerji-Metabolizma İlişkisi', [('u:ayt-biyoloji', 'Canlılık ve Enerji', .5)], {'k': MOVED}),
    ('Ekosistemin Bileşenleri', [(TB, 'Ekosistem ekolojisi ve çevre', 1)], {}),
    ('Tür İçi ve Türler Arası Etkileşimler', [(AB, 'Komünite ve popülasyon ekolojisi', 1)], {'k': MOVED, 'n': 'Komünite ekolojisi klasikte AYT konusuydu.'}),
    ('Süksesyon ve Popülasyon Dinamikleri', [(AB, 'Komünite ve popülasyon ekolojisi', 1.5)], {'k': MOVED, 'n': 'Popülasyon ekolojisi klasikte AYT konusuydu.'}),
    ('Ekosistemde Madde ve Enerji Akışı', [(TB, 'Ekosistem ekolojisi ve çevre', 1)], {}),
    ('Madde Döngüleri (Su, Karbon, Azot)', [(TB, 'Ekosistem ekolojisi ve çevre', 1)], {}),
    ('Ekolojik Sürdürülebilirlik', [(TB, 'Ekosistem ekolojisi ve çevre', .5)], {}),
    ('Ekolojik Ayak İzi, Koruma ve Atık Yönetimi', [(TB, 'Ekosistem ekolojisi ve çevre', .5)], {}),
]

_OSM = (TH, 'Osmanlı kuruluş, yükselme ve teşkilatı')
M['tyt-tar'] = [
    ('Tarih Öğrenmenin Faydaları', [], {'n': 'TYT\'de 2018–2026 arası tarih bilimi sorusu çıkmadı (AYT\'de her yıl 1).'}),
    ('Tarihin Doğası', [], {'n': 'TYT\'de çıkmadı; AYT\'de "tarih bilimi" her yıl 1 soru.'}),
    ('Tarihsel Bilginin Üretim Süreci', [], {'n': 'TYT\'de çıkmadı; AYT\'de "tarih bilimi" her yıl 1 soru.'}),
    ('Tarih Araştırma ve Yazımında Dijitalleşme', [], {'k': NEW, 'n': 'Maarif\'le gelen konu.'}),
    ('Tarım Devrimi’nin Eski Çağ Medeniyetlerindeki Yerleşmeye ve Ekonomiye Etkisi', [], {'n': 'TYT\'de çıkmadı; AYT\'de "İlk Çağ uygarlıkları" her yıl 1.'}),
    ('Eski Çağ Medeniyetlerinde Yönetim ve Ordu', [], {'n': 'TYT\'de çıkmadı; AYT\'de "İlk Çağ uygarlıkları" her yıl 1.'}),
    ('Eski Çağ Medeniyetlerinde Hukuk', [], {'n': 'TYT\'de çıkmadı.'}),
    ('Eski Çağ’da İnançlar ile Bilim ve Sanat Anlayışları', [], {'n': 'TYT\'de çıkmadı.'}),
    ('Türklerde Konargöçer Yaşam', [(TH, 'İslamiyet öncesi Türk tarihi', 1)], {}),
    ('Orta Çağ’da Yaşanan Kitlesel Göçler', [(TH, 'İslamiyet öncesi Türk tarihi', 1)], {}),
    ('Orta Çağ’daki Başlıca Devletlerin Yönetim ve Ordu Yapıları', [(TH, 'İslamiyet öncesi Türk tarihi', .5)], {}),
    ('Orta Çağ’daki Ticaret Yolları', [(TH, 'İslamiyet öncesi Türk tarihi', .3)], {}),
    ('Orta Çağ’daki Başlıca Medeniyet Havzalarında Bilim, Kültür ve Sanat', [(TH, 'İlk Türk-İslam devletleri', .5)], {}),
    ('Meydana Gelen Önemli Askerî Mücadeleler', [(TH, 'İlk Türk-İslam devletleri', 1), (TH, 'Türkiye Selçukluları ve beylikler', 1)], {}),
    ('Türk Devlet ve Ordu Teşkilatında Meydana Gelen Değişim', [(TH, 'İlk Türk-İslam devletleri', 1)], {}),
    ('Türklerin Sosyal Yaşamları ve Ekonomik Faaliyetleri', [(TH, 'İlk Türk-İslam devletleri', .7), (TH, 'Türkiye Selçukluları ve beylikler', .5)], {}),
    ('Türk-İslam Medeniyetinin Bilim, Kültür, Eğitim ve Sanat Alanlarında Ortaya Çıkardığı Etkiler', [(TH, 'İlk Türk-İslam devletleri', 1)], {}),
    ('Osmanlı’nın Kuruluşuna Dair Farklı Görüşler', [(*_OSM, .7)], {}),
    ('Osmanlı’nın Anadolu ve Rumeli’deki Siyasi ve Askerî Mücadeleleri', [(*_OSM, 1)], {}),
    ('Osmanlı’nın Devletleşme Süreci ile Ordu, Hukuk ve Toprak Sistemleri Arasındaki İlişkiler', [(*_OSM, 1.5)], {}),
    ('Osmanlı’nın Fethettiği Topraklarda Kalıcı Olabilmek İçin İzlediği Politikalar', [(*_OSM, 1)], {}),
    ('Osmanlı’nın İlim ve İrfan Geleneğinin Oluşmasında Mekânların ve Kişilerin Etkisi', [(*_OSM, .5)], {}),
    ('1453-1683 Siyasi ve Askerî Mücadeleler', [(*_OSM, 1)], {}),
    ('Osmanlı’nın Yönetim ve Ordu Yapısında Meydana Gelen Değişim', [(*_OSM, .7)], {}),
    ('Avrupa’nın Sömürgeci Politikalarının Etkileri', [(TH, 'Osmanlı 17. ve 18. yüzyıl', .5)], {}),
    ('Osmanlı Devleti’ndeki Önemli İsyanların Neden ve Sonuçları', [(TH, 'Osmanlı 17. ve 18. yüzyıl', 1)], {}),
    ('1453-1683 Osmanlı’da Bilim, Kültür, Eğitim ve Sanat', [(*_OSM, .5)], {}),
]

M['tyt-cog'] = [
    ('Coğrafya Biliminin Konusu ve Bölümleri', [(TC, 'Doğa ve insan', 1)], {}),
    ('Niçin Coğrafya Öğrenmeliyiz?', [(TC, 'Doğa ve insan', .5)], {}),
    ('Coğrafya Biliminin Gelişimi', [(TC, 'Doğa ve insan', .5)], {}),
    ('Mekânın Aynası Haritalar', [(TC, 'Harita bilgisi', 1)], {}),
    ('Türkiye’nin Coğrafi Konumu', [(TC, 'Dünya’nın şekli, hareketleri, konum', 1)], {}),
    ('Mekânsal Bilgi Teknolojilerinin Bileşenleri', [], {'k': NEW, 'n': 'Maarif\'le gelen konu (CBS); geçmiş YKS\'de yok.'}),
    ('Hava Olayları ve Günlük Hayata Etkileri', [(TC, 'İklim', 1)], {}),
    ('İklim Sisteminin Bileşen ve Değişkenleri', [(TC, 'İklim', 1)], {}),
    ('İklim Türleri', [(TC, 'İklim', 1)], {}),
    ('İklim Sisteminde Yaşanan Değişiklikler', [(TC, 'İklim', .5)], {}),
    ('Nüfusun Tarihsel Değişimi ve Geleceği', [(TC, 'Nüfus ve göç', 1)], {}),
    ('Nüfusun Dağılışı ve Hareketleri', [(TC, 'Nüfus ve göç', 1)], {}),
    ('Demografik Dönüşüm ve Nüfus Piramitleri', [(TC, 'Nüfus ve göç', 1)], {}),
    ('Nüfusla İlgili Fırsat, Sorun ve Politikalar', [(TC, 'Nüfus ve göç', .7)], {}),
    ('Ekonomik Faaliyetleri Etkileyen Coğrafi Faktörler', [(TC, 'Ekonomik faaliyetler', 1)], {}),
    ('Tehlike, Risk ve Afet', [(TC, 'Doğal afetler ve ekstrem olaylar', 1)], {}),
    ('Afet Türleri', [(TC, 'Doğal afetler ve ekstrem olaylar', 1.5)], {}),
    ('Bütüncül Afet Yönetimi', [(TC, 'Doğal afetler ve ekstrem olaylar', .5)], {}),
    ('Bölge ve Bölge Sınırı', [(TC, 'Bölgeler', 1)], {}),
    ('Coğrafi Bakış', [(TC, 'Bölgeler', .5)], {}),
    ('CBS ve Uzaktan Algılamanın Uygulama Alanları', [], {'k': NEW, 'n': 'Maarif\'le gelen konu (CBS); geçmiş YKS\'de yok.'}),
    ('Mekânsal Verilerin Haritalara Aktarılması', [(TC, 'Harita bilgisi', .5)], {}),
    ('Tektonik Süreçler', [(TC, 'Yer şekilleri, iç ve dış kuvvetler', 1)], {}),
    ('İklim ve Kayaç Yapısının Aşınma ve Çözünme Süreçlerine Etkisi', [(TC, 'Yer şekilleri, iç ve dış kuvvetler', .7)], {}),
    ('Aşınım ve Birikim Süreçlerinin Yeryüzü Şekillerinin Oluşumuna Etkisi', [(TC, 'Yer şekilleri, iç ve dış kuvvetler', 1)], {}),
    ('Yeryüzü Şekilleri ile İlgili Gözlem ve Saha Çalışması', [(TC, 'Yer şekilleri, iç ve dış kuvvetler', .2)], {}),
    ('Yeryüzü Şekilleri ile Beşerî Faaliyetler Arasındaki Etkileşim', [(TC, 'Yer şekilleri, iç ve dış kuvvetler', .3)], {}),
    ('Yerleşmelerin Kuruluşu ve Gelişimi', [], {'n': 'TYT\'de çıkmadı; AYT\'de "yerleşme ve şehirler" yılda ~1,8.'}),
    ('Yerleşmelerin Fonksiyonları', [], {'n': 'TYT\'de çıkmadı; AYT\'de "yerleşme ve şehirler" yılda ~1,8.'}),
    ('Ekonomik Faaliyetlerin Özellikleri', [(TC, 'Ekonomik faaliyetler', .5)], {}),
    ('Ekonomik Sektörler ve Gelişmişlik', [(TC, 'Ekonomik faaliyetler', .5)], {}),
    ('Türkiye Ekonomisinin Sektörel Dağılımı', [(TC, 'Ekonomik faaliyetler', .5)], {}),
    ('Afetlerle Mücadelede İyi Uygulama Örnekleri', [(TC, 'Doğal afetler ve ekstrem olaylar', .3)], {}),
    ('Afetlere Karşı Dirençli Yaşam Alanları', [(TC, 'Doğal afetler ve ekstrem olaylar', .3)], {}),
    ('Afetlerden Korunma', [(TC, 'Doğal afetler ve ekstrem olaylar', .3)], {}),
    ('Afet Bilinci', [(TC, 'Doğal afetler ve ekstrem olaylar', .3)], {}),
    ('Türk Kültürünün Mekânsal Özellikleri', [], {'n': 'TYT\'de çıkmadı; AYT\'de "kültür bölgeleri" yılda ~1,1.'}),
]

M['tyt-fel'] = [
    ('Felsefenin Anlamı', [(TFE, 'Felsefenin anlamı ve felsefi düşünce', 1)], {}),
    ('Felsefi Düşüncenin Özellikleri', [(TFE, 'Felsefenin anlamı ve felsefi düşünce', 1)], {}),
    ('Felsefi Düşüncenin Gelişimi', [(TFE, 'Felsefe tarihi', 1)], {}),
    ('Felsefi Sorunun Temel Özellikleri', [(TFE, 'Felsefenin anlamı ve felsefi düşünce', 1)], {}),
    ('Felsefenin Diğer Alanlarla İlişkisi', [(TFE, 'Felsefenin anlamı ve felsefi düşünce', .5)], {}),
    ('Felsefenin Bireysel ve Toplumsal İşlevi', [(TFE, 'Felsefenin anlamı ve felsefi düşünce', .5)], {}),
    ('Düşünme ve Dil İlişkisi', [(TFE, 'Felsefenin anlamı ve felsefi düşünce', .3)], {}),
    ('Mantık ve Argümantasyonun Temel Kavramları', [(AFE, 'Mantığa Giriş', 1)], {'k': MOVED, 'n': 'TYT\'de çıkmadı; klasikte AYT felsefe grubunda (mantık) soruluyordu.'}),
    ('Argümantasyonun Yapısı', [(AFE, 'Klasik Mantık', 1)], {'k': MOVED, 'n': 'TYT\'de çıkmadı; klasikte AYT felsefe grubunda (mantık) soruluyordu.'}),
    ('Varlık Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Varlık felsefesi', 1)], {}),
    ('Varlık Felsefesinin Temel Problemleri: Varlığın Var Olup Olmadığı, Varlığın Ne Olduğu', [(TFE, 'Varlık felsefesi', 1)], {}),
    ('Bilgi Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Bilgi felsefesi', 1)], {}),
    ('Bilgi Felsefesinin Temel Problemleri: Bilginin İmkânı, Kaynağı ve Doğruluk Ölçütleri', [(TFE, 'Bilgi felsefesi', 1.5)], {}),
    ('Ahlak Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Ahlak felsefesi', 1)], {}),
    ('Ahlak Felsefesinin Temel Problemleri: Evrensel Ahlak Yasasının İmkânı Özgürlük-Sorumluluk İlişkisi', [(TFE, 'Ahlak felsefesi', 1.5)], {}),
    ('Estetik ve Sanat Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Sanat felsefesi', 1)], {}),
    ('Estetik ve Sanat Felsefesinin Temel Problemleri: Sanatın Ne Olduğu, Güzellik ve Ortak Estetik Yargıların İmkânı', [(TFE, 'Sanat felsefesi', 1)], {}),
    ('Siyaset Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Siyaset felsefesi', 1)], {}),
    ('Devletin Kökeni, İktidarın Kaynağı ve Meşruiyeti', [(TFE, 'Siyaset felsefesi', 1)], {}),
    ('İdeal Düzen ve Ütopyalar', [(TFE, 'Siyaset felsefesi', .5)], {}),
    ('Din Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Din felsefesi', 1)], {}),
    ('Tanrı’nın Varlığına İlişkin Görüşler ve Argümanlar', [(TFE, 'Din felsefesi', 1)], {}),
    ('Evrenin Sonluluğu-Sonsuzluğu ve Ruhun Ölümsüzlüğü', [(TFE, 'Din felsefesi', .5)], {}),
    ('Bilim Felsefesinin Konusu ve Temel Kavramları', [(TFE, 'Bilim felsefesi', 1)], {}),
    ('Bilim Felsefesinin Temel Problemleri: Bilimin Ne Olduğu, Bilimi Oluşturan Unsurlar', [(TFE, 'Bilim felsefesi', 1)], {}),
]

_KM = (TD, 'Vahiy ve Akıl')
M['tyt-din'] = [
    ('İnsan ve İnsanın Yaratılışı', [(TD, 'Allah İnsan İlişkisi', .5)], {}),
    ('Doğruyu Arayan Bir Varlık Olarak İnsan', [(TD, 'Bilgi ve İnanç', .5)], {}),
    ('İbadet ve Dua Eden Bir Varlık Olarak İnsan', [(TD, 'İslam ve İbadet', .5)], {}),
    ('Kur’an’dan Mesajlar', [(*_KM, .2)], {'n': 'Her ünitenin "Kur\'an\'dan Mesajlar" kısmı; ayet yorumu sorularında kullanılır.'}),
    ('İman ve İmanın mahiyeti', [(TD, 'Bilgi ve İnanç', 1)], {}),
    ('İslam’da İman Esasları', [(TD, 'Bilgi ve İnanç', 1.5)], {}),
    ('İmanın Bireye ve Topluma Kazandırdıkları', [(TD, 'Bilgi ve İnanç', .5)], {}),
    ('İslam’da İbadetin Kapsamı', [(TD, 'İslam ve İbadet', 1)], {}),
    ('İslam’da Temel İbadetler', [(TD, 'İslam ve İbadet', 1)], {}),
    ('İnsan ve İbadet', [(TD, 'İslam ve İbadet', .5)], {}),
    ('İslam’da Ahlakın Mahiyeti', [(TD, 'Gençlik ve Değerler', 1)], {}),
    ('Ahlakın Temel Unsurları', [(TD, 'Gençlik ve Değerler', 1)], {}),
    ('Ahlaki Tutum ve Davranışlar', [(TD, 'Gençlik ve Değerler', 1)], {}),
    ('Hz. Muhammed’in Beşerî ve Peygamberlik Yönü', [(TD, 'Hz. Muhammed (S.A.V)', 1)], {}),
    ('Hz. Muhammed’in Örnekliği', [(TD, 'Hz. Muhammed (S.A.V)', 1)], {}),
    ('Kültürümüzde Hz. Muhammed ve Ehlibeyt Sevgisi', [(TD, 'Hz. Muhammed (S.A.V)', .5)], {}),
    ('İslam’da Bilgi ve Bilginin Kaynakları', [(TD, 'Bilgi ve İnanç', 1)], {}),
    ('Allah-Âlem İlişkisi', [(TD, 'Allah İnsan İlişkisi', 1)], {}),
    ('Allah’ın Varlığının Delilleri', [(TD, 'Allah İnsan İlişkisi', 1)], {}),
    ('Allah’ı İsim ve Sıfatlarıyla Tanımak', [(TD, 'Allah İnsan İlişkisi', 1)], {}),
    ('İslam’ın Tevhit İlkesi', [(TD, 'Din ve İslam', 1)], {}),
    ('İslam’da Adalet ve Eşitlik', [(TD, 'Din ve İslam', .5)], {}),
    ('İslam ve Barış', [(TD, 'Din ve İslam', .5)], {}),
    ('İnsan, Çevre ve Ahlak', [(TD, 'Din, Kültür ve Medeniyet', .5)], {}),
    ('Teknoloji ve Ahlak', [(TD, 'Din, Kültür ve Medeniyet', .5)], {}),
    ('Çevre ve Teknoloji', [(TD, 'Din, Kültür ve Medeniyet', .5)], {}),
    ('Dinî Yorum Farklılıklarının Sebepleri', [(TD, 'İslam Düşüncesinde İtikadi, Siyasi ve Fıkhi Yorumlar', 1)], {}),
    ('İslam Düşüncesinde İtikadi-Siyasi ve Fıkhi Yorumlar', [(TD, 'İslam Düşüncesinde İtikadi, Siyasi ve Fıkhi Yorumlar', 1.5)], {}),
]

DORTGEN_N = 'Klasikte TYT geometride yılda ~3,2 + AYT\'de ~0,6 soru (çokgenler ve dörtgenler). Maarif\'te 11. sınıfa geçti; hangi oturumda sorulacağını ÖSYM henüz açıklamadı.'
M['ayt-mat'] = [
    ('İki Nicel Değişkenli Veriler', [], {'k': NEW, 'n': 'AYT\'de geçmişte veri sorusu yok; TYT\'de "veri ve istatistik" yılda ~2.'}),
    ('Başkalarının İki Nicel Değişkenli Verileri İnceleme', [], {'k': NEW, 'n': 'Maarif\'le gelen konu.'}),
    ('Dörtgenlerin Özellikleri', [(TG, 'Çokgenler ve dörtgenler', 1.5), (AG, 'Çokgenler ve dörtgenler', 1.5)], {'k': MOVED, 'n': DORTGEN_N}),
    ('Özel Dörtgenler Arasındaki İlişkiler', [(TG, 'Çokgenler ve dörtgenler', 1.5), (AG, 'Çokgenler ve dörtgenler', 1.5)], {'k': MOVED, 'n': DORTGEN_N}),
    ('Çokgenlerin Sınıflandırılması', [(TG, 'Çokgenler ve dörtgenler', .3), (AG, 'Çokgenler ve dörtgenler', .3)], {'k': MOVED}),
    ('Dışbükey Çokgenlerin Özellikleri', [(TG, 'Çokgenler ve dörtgenler', .5), (AG, 'Çokgenler ve dörtgenler', .5)], {'k': MOVED}),
    ('Çokgenlerle İlgili Problemler', [(TG, 'Çokgenler ve dörtgenler', 1), (AG, 'Çokgenler ve dörtgenler', 1)], {'k': MOVED, 'n': DORTGEN_N}),
    ('Trigonometrik Fonksiyonlar ve Nitel Özellikleri', [(AM, 'Trigonometri', 2)], {}),
    ('Trigonometrik Fonksiyonlarla Denklemler İçeren Problemler', [(AM, 'Trigonometri', 1)], {}),
    ('Üstel Fonksiyonlar ve Nitel Özellikleri', [(AM, 'Üstel ve logaritmik fonksiyonlar', .7)], {}),
    ('Üstel Fonksiyonların Ters Fonksiyonları', [(AM, 'Üstel ve logaritmik fonksiyonlar', .3)], {}),
    ('Logaritmik Fonksiyonlar ve Nitel Özellikleri', [(AM, 'Üstel ve logaritmik fonksiyonlar', 1)], {}),
    ('Üstel ve Logaritmik Fonksiyonlarla Denklem ve Eşitsizlikler İçeren Problemler', [(AM, 'Üstel ve logaritmik fonksiyonlar', 1)], {}),
    ('Fonksiyonların Bileşkesi', [(AM, 'Fonksiyonlar', 1)], {'dep': [(AM, 'Türev'), (AM, 'Limit ve süreklilik')]}),
    ('Fonksiyonlarda Dört İşlem', [(AM, 'Fonksiyonlar', .5)], {}),
]

OPTIK_N = 'Optik klasikte TYT fizikteydi (yılda ~1,3 soru). Maarif\'te 11. sınıfa geçti; 2028\'de AYT\'de beklenir, ÖSYM henüz açıklamadı.'
_OP = (TF, 'Optik')
M['ayt-fiz'] = [
    ('Serbest Düşme', [(AF, 'Sabit ivmeli hareket', 1), (AF, 'Atışlar', .3)], {}),
    ('İki Boyutta Sabit İvmeli Hareket', [(AF, 'Atışlar', 1)], {}),
    ('Newton Hareket Yasaları', [(AF, 'Newton’un hareket yasaları', 1)], {'dep': AYT_MEKANIK}),
    ('Sürtünme Kuvveti', [], {'n': 'Kaynakta ayrı sınıflanmıyor; sürtünmeli sorular Newton ve enerji soruları içinde sayılıyor.',
                              'dep': [(AF, 'Newton’un hareket yasaları'), (AF, 'Enerji ve hareket')]}),
    ('Limit Hız', [], {'n': '2018–2026 AYT\'de ayrı soru çıkmadı.'}),
    ('Çembersel Hareket', [(AF, 'Düzgün çembersel hareket', 1)], {'dep': [(AF, 'Kütle çekim ve Kepler yasaları'), (AF, 'Dönerek öteleme ve açısal momentum')]}),
    ('Elektriksel Kuvvet ve Elektriksel Alan', [(AF, 'Elektriksel kuvvet, alan ve potansiyel', 1)], {}),
    ('Manyetik Alan ve Manyetik Kuvvet', [(AF, 'Manyetizma ve elektromanyetik indükleme', 1)], {'dep': [(AF, 'Alternatif akım ve transformatörler')]}),
    ('İndüksiyon Akımı', [(AF, 'Manyetizma ve elektromanyetik indükleme', 1)], {'dep': [(AF, 'Alternatif akım ve transformatörler')]}),
    ('Transformatörler', [(AF, 'Alternatif akım ve transformatörler', 1)], {}),
    ('Işık Şiddeti, Işık Akısı ve Aydınlanma', [(*_OP, .5)], {'k': MOVED, 'n': OPTIK_N}),
    ('Düzlem Aynalar', [(*_OP, 1)], {'k': MOVED, 'n': OPTIK_N}),
    ('Küresel Aynalar', [(*_OP, 1)], {'k': MOVED, 'n': OPTIK_N}),
    ('Kırılma', [(*_OP, 1)], {'k': MOVED, 'n': OPTIK_N}),
    ('Görünür Derinlik', [(*_OP, .3)], {'k': MOVED, 'n': OPTIK_N}),
    ('Fiber Optik', [(*_OP, .2)], {'k': MOVED, 'n': OPTIK_N}),
    ('Prizmalar', [(*_OP, .4)], {'k': MOVED, 'n': OPTIK_N}),
    ('Mercekler', [(*_OP, 1)], {'k': MOVED, 'n': OPTIK_N}),
]

M['ayt-kim'] = [
    ('Tepkimelerde Enerji Değişimi', [(AK, 'Kimyasal tepkimelerde enerji', 1)], {}),
    ('Maddelerin Enerji Kaynağı Olma Potansiyeli', [(AK, 'Kimyasal tepkimelerde enerji', .3)], {}),
    ('Bağ Enerjileriyle Tepkime Entalpisi', [(AK, 'Kimyasal tepkimelerde enerji', 1)], {}),
    ('Standart Oluşum Entalpileriyle Tepkime Entalpisi', [(AK, 'Kimyasal tepkimelerde enerji', 1)], {}),
    ('Tepkimelerin Gerçekleşme Şartları', [(AK, 'Kimyasal tepkimelerde hız', .5)], {}),
    ('Ortalama Tepkime Hızı', [(AK, 'Kimyasal tepkimelerde hız', 1)], {}),
    ('Tepkime Hızına Etki Eden Faktörler', [(AK, 'Kimyasal tepkimelerde hız', 1)], {}),
    ('Hız Denklemi (Deneysel Veriyle)', [(AK, 'Kimyasal tepkimelerde hız', 1)], {}),
    ('Tersinir Tepkimeler ve Denge', [(AK, 'Kimyasal denge', .7)], {}),
    ('Denge Sabiti ve Tepkime Oranı', [(AK, 'Kimyasal denge', 1)], {'dep': [(AK, 'Asit-baz dengesi'), (AK, 'Çözünürlük dengesi')]}),
    ('Dengeyi Etkileyen Faktörler', [(AK, 'Kimyasal denge', 1)], {}),
    ('Suyun Otoiyonizasyonu', [(AK, 'Asit-baz dengesi', .5)], {}),
    ('Asit-Baz Teorileri', [(AK, 'Asit-baz dengesi', .7), (TK, 'Asitler, bazlar ve tuzlar', 1)], {'n': 'TYT\'deki "asitler, bazlar ve tuzlar" (yılda ~1) Maarif\'te bu üniteye geçti.'}),
    ('Asitlerin ve Bazların Kuvveti', [(AK, 'Asit-baz dengesi', .7), (TK, 'Asitler, bazlar ve tuzlar', .5)], {}),
    ('pH Hesaplamaları', [(AK, 'Asit-baz dengesi', 1)], {}),
    ('Nötralleşme ve Titrasyon', [(AK, 'Asit-baz dengesi', 1), (TK, 'Asitler, bazlar ve tuzlar', .5)], {}),
    ('Asidik ve Bazik Ürün Seçimi', [(AK, 'Asit-baz dengesi', .2), (TK, 'Asitler, bazlar ve tuzlar', .3)], {}),
    ('Çözünürlük Dengesi ve Kçç', [(AK, 'Çözünürlük dengesi', 1)], {}),
    ('Tuzların Çözünürlüğüne Etki Eden Faktörler (Sıcaklık, Ortak İyon)', [(AK, 'Çözünürlük dengesi', .7)], {}),
    ('Fermantasyonla Yeşil Hidrojen', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de yok.'}),
    ('Nanoteknolojik Ürünler', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de yok.'}),
    ('Mikroplastik ve Nanoplastikler', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de yok.'}),
]

_SED = (AB, 'Sinir, endokrin sistem ve duyu organları')
HOMEO_N = 'Maarif\'te yeni çerçeve; ayrı soru olarak sınıflanmıyor, sistem sorularının içinde geçer.'
SISTEMLER = [_SED, (AB, 'Dolaşım ve bağışıklık'), (AB, 'Solunum sistemi'), (AB, 'Üriner (boşaltım) sistem')]
M['ayt-biy'] = [
    ('Canlılarda Uyaranlara Tepki', [(AB, 'Bitki biyolojisi', .3)], {}),
    ('Bitkisel Hormonlar', [(AB, 'Bitki biyolojisi', 1)], {'n': 'Bitki biyolojisi ünitesinin (yılda ~1,7) hormon/tepki kısmı; yapı, taşıma ve üreme 12. sınıfta.'}),
    ('Bitkilerde Tepki Mekanizmaları (Tropizma, Nasti)', [(AB, 'Bitki biyolojisi', 1)], {}),
    ('Duyu Reseptörleri ve Duyu Organları', [(*_SED, 1)], {}),
    ('Nöronlar, Sinyal İletimi ve Sinaps', [(*_SED, 1)], {}),
    ('Hayvanlarda Sinir Sistemi Farklılıkları', [(*_SED, .2)], {}),
    ('İnsan Sinir Sisteminin Yapısı', [(*_SED, 1)], {}),
    ('Refleksler', [(*_SED, .4)], {}),
    ('Kemik, Eklem ve Kaslar', [(AB, 'Destek ve hareket sistemi', 1)], {}),
    ('Kas Kasılma Mekanizması', [(AB, 'Destek ve hareket sistemi', 1)], {}),
    ('Bağışıklık (Doğal, Kazanılmış)', [(AB, 'Dolaşım ve bağışıklık', .8)], {}),
    ('Alerji', [(AB, 'Dolaşım ve bağışıklık', .1)], {}),
    ('Homeostazi ve Önemi', [], {'k': NEW, 'n': HOMEO_N, 'dep': SISTEMLER}),
    ('Homeostatik Süreçler', [], {'k': NEW, 'n': HOMEO_N, 'dep': SISTEMLER}),
    ('Pozitif ve Negatif Geri Bildirim', [], {'k': NEW, 'n': HOMEO_N, 'dep': [_SED]}),
    ('Sinir Sistemi ve Homeostazi', [(*_SED, .3)], {}),
    ('Endokrin Sistem ve Homeostazi', [(*_SED, 1.2)], {}),
    ('Dolaşım Sistemi ve Homeostazi', [(AB, 'Dolaşım ve bağışıklık', 1.2)], {}),
    ('Solunum Sistemi ve Homeostazi', [(AB, 'Solunum sistemi', 1)], {}),
    ('Boşaltım Sistemi ve Homeostazi', [(AB, 'Üriner (boşaltım) sistem', 1)], {}),
    ('Sistemlerin Eş Güdümlü Çalışması', [], {'k': NEW, 'n': HOMEO_N, 'dep': SISTEMLER}),
    ('Homeostazi Bozuklukları (Diyabet, Tansiyon, Obezite)', [], {'k': NEW, 'n': HOMEO_N, 'dep': [_SED]}),
]

_SIIR = (AE, 'Şiir bilgisi ve edebî sanatlar')
_ANL = (AE, 'Anlatmaya bağlı metin bilgisi')
_OGR = (AE, 'Öğretici metinler')
M['ayt-edb'] = [
    ('Şiir (İmge, Sembol, Söz Sanatları)', [(*_SIIR, .5)], {}),
    ('Deneme', [(*_OGR, 1)], {}),
    ('Mülakat', [(*_OGR, .5)], {}),
    ('Hikâye (Anlamı Oluşturan Unsurlar)', [(*_ANL, 1)], {}),
    ('İstiklal Marşı', [(AE, 'Cumhuriyet Dönemi şiiri', .2)], {}),
    ('Cumhuriyet Dönemi Şiiri', [(AE, 'Cumhuriyet Dönemi şiiri', 1)], {}),
    ('Hikâye', [(*_ANL, 1)], {}),
    ('Gezi Yazısı', [(*_OGR, .5)], {}),
    ('Şiir', [(*_SIIR, .3)], {}),
    ('Roman ve Üslup', [(AE, 'Cumhuriyet Dönemi roman ve hikâyesi', .5)], {}),
    ('Tiyatro', [(AE, 'Tiyatro', 1)], {}),
    ('Eleştiri', [(*_OGR, .5)], {}),
    ('Otobiyografi', [(*_OGR, .5)], {}),
    ('Koşuk ve Türkü', [(AE, 'İslamiyet öncesi ve geçiş dönemi', .3), (AE, 'Halk edebiyatı', .3)], {}),
    ('Koşma ve Ninni', [(AE, 'Halk edebiyatı', .5)], {}),
    ('Masal', [(AE, 'Halk edebiyatı', .2)], {}),
    ('Gazel', [(AE, 'Divan edebiyatı', 1)], {}),
    ('Saf Şiir', [(AE, 'Cumhuriyet Dönemi şiiri', .2)], {}),
    ('Söyleşi', [(*_OGR, .3)], {}),
    ('Destan', [(AE, 'İslamiyet öncesi ve geçiş dönemi', .5)], {}),
    ('Mesnevi', [(AE, 'Divan edebiyatı', .7)], {}),
    ('Fabl', [(*_ANL, .2)], {}),
    ('Dede Korkut Hikâyeleri', [(AE, 'İslamiyet öncesi ve geçiş dönemi', .3)], {}),
    ('Tanzimat Dönemi', [(AE, 'Tanzimat edebiyatı', 1)], {}),
    ('Servetifünun Romanı ve Fecriati Şiiri', [(AE, 'Servetifünun ve Fecriati', 1)], {}),
    ('Millî Edebiyat Hikâyesi', [(AE, 'Millî Edebiyat', 1)], {}),
    ('Karagöz ve Geleneksel Türk Tiyatrosu', [(AE, 'Tiyatro', 1)], {}),
    ('Mektup', [(*_OGR, .3)], {}),
    ('Dilekçe', [(*_OGR, .1)], {}),
    ('E-posta', [(*_OGR, .1)], {}),
    ('Türk Dünyasından Hikâye', [(*_ANL, .3)], {}),
    ('Orhun Abideleri', [(AE, 'İslamiyet öncesi ve geçiş dönemi', .5)], {}),
    ('Anı', [(*_OGR, .3)], {}),
    ('Dîvânu Lugâti\'t-Türk', [(AE, 'İslamiyet öncesi ve geçiş dönemi', .3)], {}),
    ('Âşık Tarzı Halk Şiiri ve Atışma', [(AE, 'Halk edebiyatı', .5)], {}),
    ('Roman (Yazarın Yaşamından İzler)', [(AE, 'Cumhuriyet Dönemi roman ve hikâyesi', .3)], {}),
    ('Biyografi', [(*_OGR, .3)], {}),
    ('Tezkire', [(AE, 'Divan edebiyatı', .3)], {}),
    ('Radyo Tiyatrosu', [(AE, 'Tiyatro', .3)], {}),
    ('Küçürek Hikâye', [(*_ANL, .3)], {}),
    ('Söz Sanatları', [(*_SIIR, 1)], {}),
    ('Şiir Bilgisi (Ahenk, Ölçü, Kafiye, Nazım Biçimleri)', [(*_SIIR, 1.5)], {}),
    ('İslamiyet Öncesi ve Geçiş Dönemi Türk Edebiyatı', [(AE, 'İslamiyet öncesi ve geçiş dönemi', 2)], {}),
    ('Halk Edebiyatı (Anonim, Âşık, Tekke)', [(AE, 'Halk edebiyatı', 2)], {}),
    ('Divan Edebiyatı', [(AE, 'Divan edebiyatı', 3)], {}),
    ('Tanzimat Edebiyatı', [(AE, 'Tanzimat edebiyatı', 2)], {}),
    ('Servetifünun ve Fecriati', [(AE, 'Servetifünun ve Fecriati', 2)], {}),
    ('Millî Edebiyat Dönemi', [(AE, 'Millî Edebiyat', 2)], {}),
    ('Cumhuriyet Dönemi Roman ve Hikâyesi', [(AE, 'Cumhuriyet Dönemi roman ve hikâyesi', 2)], {}),
    ('Batı Edebiyatı Akımları', [(AE, 'Edebî akımlar ve dünya edebiyatı', 1)], {}),
]

M['ayt-tar'] = [
    ('Osmanlı’nın 1683-1789 Siyasi ve Askerî Mücadeleleri', [(AH, 'Osmanlı 17. ve 18. yüzyıl', 1)], {}),
    ('Lale Devri’nin Devlet ve Toplum Hayatına Etkileri', [(AH, 'Osmanlı 17. ve 18. yüzyıl', .5)], {}),
    ('1755 Lizbon ve 1766 İstanbul Depremlerinin Etkileri', [], {'k': NEW, 'n': 'Maarif\'le gelen konu.'}),
    ('Sanayi Devrimi’nin Meydana Getirdiği Siyasi, Sosyal ve Ekonomik Değişim', [(AH, 'Avrupa tarihi', 1)], {}),
    ('Fransız İhtilali’nin Devlet ve Toplum Hayatında Meydana Getirdiği Değişim', [(AH, 'Avrupa tarihi', 1)], {}),
    ('1789-1908 Osmanlı’da Siyasi, Askerî ve İdari Gelişmeler', [(AH, 'Osmanlı 19. yüzyıl', 1)], {}),
    ('1789-1908 Osmanlı’da Bilim, Sanat ve Teknoloji', [(AH, 'Osmanlı 19. yüzyıl', .3)], {}),
    ('Osmanlı Devleti’nde Sanayileşme Çabaları', [(AH, 'Osmanlı 19. yüzyıl', .3)], {}),
    ('1908-1918 Osmanlı’da Siyasi ve Askerî Gelişmeler', [(AH, '20. yüzyıl başında Osmanlı', 1)], {}),
    ('1908-1918 Kitlesel Göç ve Salgınlar', [(AH, '20. yüzyıl başında Osmanlı', .3)], {}),
    ('Osmanlı’nın İnsanlık Tarihine Katkıları', [], {'k': NEW, 'n': 'Maarif\'le gelen konu.'}),
]

M['ayt-cog'] = [
    ('Mekânsal Sorunlar Karşısında Coğrafya Bilimi', [(AC, 'Çevre ve toplum', .3)], {}),
    ('Web Tabanlı CBS Uygulamaları', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de yok.'}),
    ('Su Kaynakları', [(AC, 'Çevre ve toplum', .5)], {}),
    ('Türkiye’deki Su Kaynaklarının Etkileri', [(AC, 'Çevre ve toplum', .5)], {}),
    ('Yerleşmelerin Mekânsal Organizasyonları', [(AC, 'Yerleşme ve şehirler', 1)], {}),
    ('Yerleşmelerin Etki Alanları', [(AC, 'Yerleşme ve şehirler', 1)], {}),
    ('Tarımsal Faaliyetler ve Gıda Güvencesi', [(AC, 'Ekonomik faaliyetler', 1)], {}),
    ('Tarım Uygulamalarında Sürdürülebilirlik', [(AC, 'Ekonomik faaliyetler', .5)], {}),
    ('Stratejik ve Kritik Madenler', [(AC, 'Türkiye ekonomisi', 1)], {}),
    ('Enerji Kaynakları', [(AC, 'Türkiye ekonomisi', 1)], {}),
    ('Sanayileşmenin Mekânsal Etkileri', [(AC, 'Türkiye ekonomisi', .5)], {}),
    ('Gezegen Sınırı', [(AC, 'Çevre ve toplum', 1)], {}),
    ('Küresel İklim Değişikliği', [(AC, 'Çevre ve toplum', 1.5)], {}),
    ('Türkiye’de Suyun Sürdürülebilir Kullanımı', [(AC, 'Çevre ve toplum', .5)], {}),
    ('Türkiye’nin Kültürel Hinterlandı', [(AC, 'Kültür bölgeleri ve ilk medeniyetler', 1)], {}),
    ('Tarımsal Üretim: Örnek Ülke', [(AC, 'Ülkeler', .5)], {}),
    ('Sanayileşme Süreci: Örnek Ülkeler', [(AC, 'Ülkeler', 1)], {}),
    ('Madencilik Faaliyetleri: Örnek Ülke', [(AC, 'Ülkeler', .5)], {}),
    ('Enerji Kaynakları: Örnek Ülkeler', [(AC, 'Ülkeler', .5)], {}),
]

FEL_N = 'Maarif 11. sınıf felsefesi tema bazlı; klasik AYT felsefe tarihindeki en yakın kısım eşlendi.'
M['ayt-fel'] = [
    ('Çevre ve İnsan İlişkisi', [(AFE, 'Ahlak Felsefesi', .5)], {'n': FEL_N}),
    ('Çevre Etiği (İnsan Merkezci Etik, Canlı Merkezci Etik, Çevre Merkezci Etik)', [(AFE, 'Ahlak Felsefesi', .5)], {'n': FEL_N}),
    ('Teknoloji ve İnsan Hayatı', [(AFE, '20. Yüzyıl Felsefesi', .5)], {'n': FEL_N}),
    ('Teknoloji Bağlamında Ontolojik Problemler (Ontolojik Anlam Kaybı, Yabancılaşma)', [(AFE, '20. Yüzyıl Felsefesi', .5)], {'n': FEL_N}),
    ('Teknoloji Bağlamında Aksiyolojik Problemler (Güvenlik Sorunları, Değerlerin Tahribatı, Ahlaki Eylemin İmkânı)', [(AFE, '20. Yüzyıl Felsefesi', .5)], {'n': FEL_N}),
    ('Akıl-İnanç İlişkisine Yönelik Felsefi Sorular ve Problemler', [(AFE, 'Din Felsefesi', 1)], {}),
    ('Akıl-İnanç İlişkisine Yönelik Felsefi Görüş ve Argümanlar', [(AFE, 'Din Felsefesi', 1)], {}),
    ('Edebiyat Felsefe İlişkisi', [(AFE, 'Sanat Felsefesi', 1)], {}),
    ('Edebiyat Felsefe İlişkisi Problemleri (Edebî Unsurlara Felsefi Bakış, Edebî Unsurlarla Felsefe Yapma)', [(AFE, 'Sanat Felsefesi', 1)], {}),
    ('Mutluluk ve Hayat İlişkisi', [(AFE, '20. Yüzyıl Felsefesi', .5)], {'n': FEL_N}),
    ('Varoluş ve Kendi Olma', [(AFE, '20. Yüzyıl Felsefesi', 1)], {'n': FEL_N}),
    ('Hayatın Anlamına Yönelik Görüş ve Argümanlar', [(AFE, '20. Yüzyıl Felsefesi', .5)], {'n': FEL_N}),
    ('Hukuk ve İnsan', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de yok.'}),
    ('Hukukun Doğasına Yönelik Felsefi Problemler [Hukukun Gereği ve Önemi, Hukukun Kaynağı (Doğal Hukuk, Pozitif Hukuk), Ahlak-Hukuk İlişkisi]', [], {'k': NEW, 'n': 'Maarif\'le gelen konu; geçmiş YKS\'de yok.'}),
]

M['ayt-din'] = [
    ('İnsan ve Kader', [(AD, 'İnançla İlgili Meseleler', 1)], {}),
    ('Akıl, İrade ve Sorumluluk Sahibi Bir Varlık Olarak İnsan', [(AD, 'İnançla İlgili Meseleler', 1)], {}),
    ('Kur’an’dan Mesajlar', [(AD, 'Kur’an’da Bazı Kavramlar', .4)], {}),
    ('Din', [(AD, 'İslam ve Bilim', .5)], {}),
    ('Din, Felsefe ve Bilim', [(AD, 'İslam ve Bilim', 1)], {}),
    ('Din ve Sanat', [(AD, 'İslam ve Bilim', .5)], {}),
    ('Medeniyetin Oluşumu', [(AD, 'İslam ve Bilim', .5)], {}),
    ('İslam Medeniyetinin İzleri', [(AD, 'Anadolu’da İslam', 1)], {}),
    ('İslam Medeniyetinin Bugünü ve Geleceği', [(AD, 'İslam ve Bilim', .3)], {}),
    ('İnançla İlgili Felsefi Yaklaşımlar', [(AD, 'İnançla İlgili Meseleler', 1)], {}),
    ('Kötülük Problemi', [(AD, 'İnançla İlgili Meseleler', .5)], {}),
    ('Yeni Dinî Hareketler ve Din İstismarı', [(AD, 'Güncel Dini Meseleler', 1)], {}),
    ('Yahudilik', [(AD, 'Yahudilik ve Hristiyanlık', 1)], {}),
    ('Hristiyanlık', [(AD, 'Yahudilik ve Hristiyanlık', 1)], {}),
]


def main():
    subjects = {}
    for ex in CUR['exams']:
        for s in ex['subjects']:
            ts = [t for u in s.get('units', []) for t in u.get('topics', [])]
            subjects[s['id']] = ts
    # ağırlık toplamları (aynı adlı konular dahil)
    wsum = defaultdict(float)
    plan = {}
    for sid, entries in M.items():
        byname = {}
        for e in entries:
            byname.setdefault(e[0], e)
        missing = [t['name'] for t in subjects[sid] if t['name'] not in byname]
        extra = [n for n in byname if n not in {t['name'] for t in subjects[sid]}]
        assert not missing and not extra, (sid, missing, extra)
        for t in subjects[sid]:
            e = byname[t['name']]
            plan[t['id']] = (sid, t['name'], e)
            for src, un, w in e[1]:
                unit(src, un)
                wsum[(src, un)] += w
    out = {}
    used = defaultdict(float)
    for tid, (sid, name, (_, srcs, ex)) in plan.items():
        years = [0.0] * 9
        parts = []
        for src, un, w in srcs:
            v = unit(src, un)
            share = w / wsum[(src, un)] * FRAC.get((src, un), 1.0)
            for i in range(9):
                years[i] += v[i] * share
            used[(src, un)] += share
            parts.append('%s · %s (ünite yılda %s, bu konunun payı %%%d)' % (SRCNAME[src], un, ('%.2f' % (sum(v) / 9)).replace('.', ','), round(share * 100)))
        q = sum(years) / 9
        dep = 0.0
        depn = []
        for src, un in ex.get('dep', []):
            v = unit(src, un)
            dep += sum(v) / 9
            depn.append(un)
        kind = ex.get('k') or ('data' if srcs else 'none')
        rec = {'q': round(q, 3), 'y': [round(x, 2) for x in years], 'k': kind}
        if parts:
            rec['s'] = '; '.join(parts)
        if ex.get('n'):
            rec['n'] = ex['n']
        if dep > 0:
            rec['d'] = round(dep, 2)
            rec['dn'] = ', '.join(depn)
        out[tid] = rec
    # eşlenmeyen klasik üniteler (müfredatta henüz yok / 12. sınıf)
    left = {}
    for src in list(D['rp'].keys()):
        for un, v in D['rp'][src].items():
            u = used.get((src, un), 0)
            if u < .999 and sum(v) > 0:
                left.setdefault(SRCNAME[src], []).append([un, round(sum(v) / 9 * (1 - u), 2)])
    res = {
        'version': 1,
        'fetched': '2026-12-28',
        'years': YEARS,
        'label': 'Çıkmış sorular 2018–2026 (9 sınav)',
        'sources': {
            'rp': 'rehberpanda.com – YKS soru dağılımı: 2018–2026 soruları tek tek konu konu sınıflandırılmış (resmî değil)',
            'u': 'unirehberi.com – YKS konu ve soru dağılımı tabloları (Din ve AYT felsefe grubu için; resmî değil)',
            'osym': 'ÖSYM konu dağılımı yayımlamaz. 2028 için Maarif modeline özel ÖSYM örnek sorusu (Kasım 2026 itibarıyla) yayımlanmadı.',
        },
        'notInCurriculum': left,
        'topics': out,
    }
    json.dump(res, open(os.path.join(ROOT, 'assets/topic_weights.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
    # özet
    tot = defaultdict(float)
    for tid, (sid, _, _) in plan.items():
        tot[sid] += out[tid]['q']
    for sid in M:
        print('%-8s %.1f' % (sid, tot[sid]))
    print('kalan (müfredatta yok):')
    for k, v in left.items():
        print(' ', k, v)


if __name__ == '__main__':
    main()
