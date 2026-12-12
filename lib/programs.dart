import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Bir lisans programı (YÖK Atlas satırı).
class Program {
  Program({
    required this.code,
    required this.name,
    required this.university,
    required this.city,
    required this.type,
    required this.kind,
    this.quota,
    this.placed,
    this.rank,
    this.score,
    this.nets = const {},
    this.year,
  });

  final String code;
  final String name;
  final String university;
  final String city;
  final String type; // SAY | EA | SÖZ | DİL
  final String kind; // Devlet | Vakıf | KKTC | Yurt dışı
  final int? quota, placed, rank;
  final double? score;

  /// Yerleşenlerin net ortalamaları: 'tyt-tur', 'ayt-mat' ...
  final Map<String, double> nets;
  final int? year;

  factory Program.fromJson(Map<String, dynamic> j) => Program(
    code: j['c'] as String,
    name: j['n'] as String,
    university: j['u'] as String,
    city: (j['ci'] ?? '') as String,
    type: j['t'] as String,
    kind: (j['k'] ?? 'Devlet') as String,
    quota: j['q'] as int?,
    placed: j['y'] as int?,
    rank: j['r'] as int?,
    score: (j['s'] as num?)?.toDouble(),
    nets: {for (final e in ((j['nt'] ?? <String, dynamic>{}) as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble()},
    year: j['yr'] as int?,
  );
}

/// YÖK Atlas veritabanı: assets/programs.json varsa yüklenir.
class ProgramDb {
  ProgramDb._(this.programs, this.year);
  final List<Program> programs;
  final int? year;

  static ProgramDb? _cache;
  static Future<ProgramDb?>? _loading;

  static ProgramDb? get cached => _cache;

  static Future<ProgramDb?> load() => _loading ??= () async {
    try {
      final raw = await rootBundle.loadString('assets/programs.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final list = [for (final p in j['programs'] as List) Program.fromJson(p as Map<String, dynamic>)];
      if (list.isEmpty) return null;
      return _cache = ProgramDb._(list, j['year'] as int?);
    } catch (_) {
      return null;
    }
  }();

  Program? byCode(String? c) {
    if (c == null) return null;
    for (final p in programs) {
      if (p.code == c) return p;
    }
    return null;
  }
}

/// Bölüm adı + puan türü. YÖK Atlas verisi yokken hedef seçmek için.
class Dept {
  const Dept(this.name, this.type, [this.group = '']);
  final String name, type, group;
}

const departments = <Dept>[
  // SAY — Sağlık
  Dept('Tıp', 'SAY', 'Sağlık'),
  Dept('Diş Hekimliği', 'SAY', 'Sağlık'),
  Dept('Eczacılık', 'SAY', 'Sağlık'),
  Dept('Veteriner Hekimliği', 'SAY', 'Sağlık'),
  Dept('Hemşirelik', 'SAY', 'Sağlık'),
  Dept('Fizyoterapi ve Rehabilitasyon', 'SAY', 'Sağlık'),
  Dept('Beslenme ve Diyetetik', 'SAY', 'Sağlık'),
  Dept('Ebelik', 'SAY', 'Sağlık'),
  Dept('Odyoloji', 'SAY', 'Sağlık'),
  Dept('Dil ve Konuşma Terapisi', 'SAY', 'Sağlık'),
  Dept('Ergoterapi', 'SAY', 'Sağlık'),
  // SAY — Mühendislik
  Dept('Bilgisayar Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Yazılım Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Yapay Zekâ ve Veri Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Elektrik-Elektronik Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Elektronik ve Haberleşme Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Uçak Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Havacılık ve Uzay Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Uzay Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Makine Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Mekatronik Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Endüstri Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('İnşaat Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Kimya Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Biyomedikal Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Malzeme Bilimi ve Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Metalurji ve Malzeme Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Otomotiv Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Gemi İnşaatı ve Gemi Makineleri Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Enerji Sistemleri Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Nükleer Enerji Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Çevre Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Gıda Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Harita Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Jeoloji Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Maden Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Petrol ve Doğalgaz Mühendisliği', 'SAY', 'Mühendislik'),
  Dept('Genetik ve Biyomühendislik', 'SAY', 'Mühendislik'),
  Dept('Moleküler Biyoloji ve Genetik', 'SAY', 'Fen'),
  // SAY — Fen ve diğer
  Dept('Matematik', 'SAY', 'Fen'),
  Dept('Fizik', 'SAY', 'Fen'),
  Dept('Kimya', 'SAY', 'Fen'),
  Dept('Biyoloji', 'SAY', 'Fen'),
  Dept('İstatistik', 'SAY', 'Fen'),
  Dept('Astronomi ve Uzay Bilimleri', 'SAY', 'Fen'),
  Dept('Mimarlık', 'SAY', 'Mimarlık'),
  Dept('İç Mimarlık', 'SAY', 'Mimarlık'),
  Dept('Şehir ve Bölge Planlama', 'SAY', 'Mimarlık'),
  Dept('Peyzaj Mimarlığı', 'SAY', 'Mimarlık'),
  Dept('Pilotaj', 'SAY', 'Havacılık'),
  Dept('Matematik Öğretmenliği', 'SAY', 'Öğretmenlik'),
  Dept('Fen Bilgisi Öğretmenliği', 'SAY', 'Öğretmenlik'),
  Dept('İlköğretim Matematik Öğretmenliği', 'SAY', 'Öğretmenlik'),
  Dept('Bilgisayar ve Öğretim Teknolojileri Öğretmenliği', 'SAY', 'Öğretmenlik'),
  Dept('Yönetim Bilişim Sistemleri', 'SAY', 'İşletme'),
  // EA
  Dept('Hukuk', 'EA', 'Hukuk'),
  Dept('Psikoloji', 'EA', 'Sosyal'),
  Dept('İşletme', 'EA', 'İşletme'),
  Dept('İktisat', 'EA', 'İktisat'),
  Dept('Ekonomi', 'EA', 'İktisat'),
  Dept('Uluslararası İlişkiler', 'EA', 'Siyaset'),
  Dept('Siyaset Bilimi ve Kamu Yönetimi', 'EA', 'Siyaset'),
  Dept('Siyaset Bilimi ve Uluslararası İlişkiler', 'EA', 'Siyaset'),
  Dept('Maliye', 'EA', 'İktisat'),
  Dept('Bankacılık ve Finans', 'EA', 'İşletme'),
  Dept('Uluslararası Ticaret ve Lojistik', 'EA', 'İşletme'),
  Dept('Yönetim Bilişim Sistemleri (EA)', 'EA', 'İşletme'),
  Dept('Ekonometri', 'EA', 'İktisat'),
  Dept('Turizm İşletmeciliği', 'EA', 'İşletme'),
  Dept('Havacılık Yönetimi', 'EA', 'İşletme'),
  Dept('Sınıf Öğretmenliği', 'EA', 'Öğretmenlik'),
  Dept('Okul Öncesi Öğretmenliği', 'EA', 'Öğretmenlik'),
  Dept('Rehberlik ve Psikolojik Danışmanlık', 'EA', 'Öğretmenlik'),
  Dept('Özel Eğitim Öğretmenliği', 'EA', 'Öğretmenlik'),
  Dept('Türkçe Öğretmenliği (EA)', 'EA', 'Öğretmenlik'),
  Dept('Sosyal Hizmet', 'EA', 'Sosyal'),
  Dept('Çalışma Ekonomisi ve Endüstri İlişkileri', 'EA', 'İktisat'),
  Dept('Gayrimenkul ve Varlık Değerleme', 'EA', 'İşletme'),
  Dept('Aktüerya Bilimleri', 'EA', 'İktisat'),
  // SÖZ
  Dept('Türk Dili ve Edebiyatı', 'SÖZ', 'Edebiyat'),
  Dept('Tarih', 'SÖZ', 'Sosyal'),
  Dept('Coğrafya', 'SÖZ', 'Sosyal'),
  Dept('Felsefe', 'SÖZ', 'Sosyal'),
  Dept('Sosyoloji', 'SÖZ', 'Sosyal'),
  Dept('Arkeoloji', 'SÖZ', 'Sosyal'),
  Dept('Sanat Tarihi', 'SÖZ', 'Sosyal'),
  Dept('Antropoloji', 'SÖZ', 'Sosyal'),
  Dept('Gazetecilik', 'SÖZ', 'İletişim'),
  Dept('Halkla İlişkiler ve Tanıtım', 'SÖZ', 'İletişim'),
  Dept('Radyo, Televizyon ve Sinema', 'SÖZ', 'İletişim'),
  Dept('Yeni Medya ve İletişim', 'SÖZ', 'İletişim'),
  Dept('İlahiyat', 'SÖZ', 'İlahiyat'),
  Dept('Türkçe Öğretmenliği', 'SÖZ', 'Öğretmenlik'),
  Dept('Tarih Öğretmenliği', 'SÖZ', 'Öğretmenlik'),
  Dept('Türk Dili ve Edebiyatı Öğretmenliği', 'SÖZ', 'Öğretmenlik'),
  Dept('Sosyal Bilgiler Öğretmenliği', 'SÖZ', 'Öğretmenlik'),
  Dept('Din Kültürü ve Ahlak Bilgisi Öğretmenliği', 'SÖZ', 'Öğretmenlik'),
  Dept('Bilgi ve Belge Yönetimi', 'SÖZ', 'Sosyal'),
  Dept('Psikoloji (SÖZ)', 'SÖZ', 'Sosyal'),
  // DİL
  Dept('İngilizce Mütercim ve Tercümanlık', 'DİL', 'Dil'),
  Dept('İngiliz Dili ve Edebiyatı', 'DİL', 'Dil'),
  Dept('İngilizce Öğretmenliği', 'DİL', 'Öğretmenlik'),
  Dept('Amerikan Kültürü ve Edebiyatı', 'DİL', 'Dil'),
  Dept('Almanca Öğretmenliği', 'DİL', 'Öğretmenlik'),
  Dept('Alman Dili ve Edebiyatı', 'DİL', 'Dil'),
  Dept('Mütercim ve Tercümanlık (Almanca)', 'DİL', 'Dil'),
  Dept('Rus Dili ve Edebiyatı', 'DİL', 'Dil'),
  Dept('Japon Dili ve Edebiyatı', 'DİL', 'Dil'),
  Dept('Arap Dili ve Edebiyatı', 'DİL', 'Dil'),
];

/// Hazır sıralama seçenekleri.
const rankPresets = [100, 500, 1000, 2500, 5000, 10000, 25000, 50000, 100000, 200000];
