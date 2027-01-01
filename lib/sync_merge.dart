import 'dart:convert';

/// İki cihazın yedeğini birleştirir: hiçbir kayıt kaybolmaz.
///
/// - Görev, çalışma kaydı, deneme, ödev ve okul sınavları kimliğe göre
///   birleşir (ikisinde de varsa bitmiş / daha çok çalışılmış olan kalır).
/// - Konu ilerlemesinde daha ileri durum kazanır.
/// - Silinen kayıtlar ('del') iki taraftan da silinir.
/// - Yanlış kontrolü ('rv') kayıt kimliğine göre birleşir; en son değiştirilen kalır.
/// - Ayarlar, haftalık program, notlar gibi tek parça veriler en son kaydedilen
///   cihazdan alınır.
Map<String, dynamic> mergeBackups(Map<String, dynamic> a, Map<String, dynamic> b) {
  DateTime at(Map<String, dynamic> m) => DateTime.tryParse((m['savedAt'] ?? '') as String) ?? DateTime(2000);
  final aNewer = !at(b).isAfter(at(a));
  final newer = aNewer ? a : b, older = aNewer ? b : a;

  // Silinenler (120 günden eskiler unutulur).
  final cutoff = DateTime.now().subtract(const Duration(days: 120));
  final del = <String, String>{};
  for (final m in [older, newer]) {
    for (final e in ((m['del'] ?? <String, dynamic>{}) as Map).entries) {
      final d = DateTime.tryParse('${e.value}');
      if (d != null && d.isAfter(cutoff)) del['${e.key}'] = '${e.value}';
    }
  }

  List<Map<String, dynamic>> list(Map<String, dynamic> m, String k) => [
    for (final x in (m[k] ?? const []) as List) Map<String, dynamic>.from(x as Map),
  ];

  List<Map<String, dynamic>> byId(String k, Map<String, dynamic> Function(Map<String, dynamic> n, Map<String, dynamic> o) pick) {
    // Sıra korunur: yeni cihazın sırası, sonra yalnız eskide olanlar.
    final old = {for (final x in list(older, k)) '${x['id']}': x};
    final out = <String, Map<String, dynamic>>{};
    for (final x in list(newer, k)) {
      final id = '${x['id']}';
      final o = old[id];
      out[id] = o == null ? x : pick(x, o);
    }
    for (final e in old.entries) {
      out.putIfAbsent(e.key, () => e.value);
    }
    out.removeWhere((id, _) => del.containsKey(id));
    return out.values.toList();
  }

  int work(Map<String, dynamic> t) {
    final ss = (t['ss'] ?? const []) as List;
    return ss.fold<int>(0, (s, v) => s + (v as num).toInt()) + ((t['sq'] ?? 0) as num).toInt() * 30;
  }

  Map<String, dynamic> doneWins(Map<String, dynamic> n, Map<String, dynamic> o) {
    final nd = n['dn'] == true, od = o['dn'] == true;
    if (nd != od) return nd ? n : o;
    return work(o) > work(n) ? o : n;
  }

  // Konu ilerlemesi
  final prog = <String, dynamic>{};
  final po = Map<String, dynamic>.from((older['progress'] ?? const <String, dynamic>{}) as Map);
  final pn = Map<String, dynamic>.from((newer['progress'] ?? const <String, dynamic>{}) as Map);
  for (final k in {...po.keys, ...pn.keys}) {
    final o = po[k] as Map?, n = pn[k] as Map?;
    if (o == null || n == null) {
      prog[k] = n ?? o;
      continue;
    }
    final os = (o['s'] ?? 0) as int, ns = (n['s'] ?? 0) as int;
    final base = Map<String, dynamic>.from(os > ns ? o : n);
    final ck = <int>{
      for (final v in (o['ck'] ?? const []) as List) (v as num).toInt(),
      for (final v in (n['ck'] ?? const []) as List) (v as num).toInt(),
    };
    if (ck.isNotEmpty) base['ck'] = ck.toList()..sort();
    // Seviye: en son ölçülen geçerli; kazanım işaretleri birleşir (yenisi üstün).
    DateTime la(Map m) => DateTime.tryParse('${m['la'] ?? ''}') ?? DateTime(2000);
    final lvFrom = la(o).isAfter(la(n)) ? o : n;
    if (lvFrom['lv'] != null) {
      base['lv'] = lvFrom['lv'];
      base['la'] = lvFrom['la'];
    }
    final kz = {...((o['kz'] ?? const {}) as Map), ...((n['kz'] ?? const {}) as Map)};
    if (kz.isNotEmpty) base['kz'] = kz;
    // Konu testi: en son çözülen test geçerli; işaretler de o testten gelir (birleşmez).
    if (o['qz'] != null || n['qz'] != null) {
      DateTime qa(Map m) => m['qz'] == null ? DateTime(1999) : DateTime.tryParse('${m['qa'] ?? ''}') ?? DateTime(2000);
      final q = qa(o).isAfter(qa(n)) ? o : n;
      base['qz'] = q['qz'];
      base['qa'] = q['qa'];
      base['ck'] = q['ck'] ?? const [];
    }
    prog[k] = base;
  }

  // Okul notları: yeni cihazınki esas, diğerinde olup burada olmayanlar eklenir.
  final school = <String, dynamic>{
    ...Map<String, dynamic>.from((older['school'] ?? const <String, dynamic>{}) as Map),
    ...Map<String, dynamic>.from((newer['school'] ?? const <String, dynamic>{}) as Map),
  };

  // Ayarlar: yeni cihazınki; hedef ve yaşam bilgisi boşsa diğerinden.
  final settings = Map<String, dynamic>.from((newer['settings'] ?? const <String, dynamic>{}) as Map);
  final os = Map<String, dynamic>.from((older['settings'] ?? const <String, dynamic>{}) as Map);
  if (settings['goal'] == null && os['goal'] != null) settings['goal'] = os['goal'];
  DateTime lifeAt(Map<String, dynamic> st) => DateTime.tryParse('${(st['life'] as Map?)?['at'] ?? ''}') ?? DateTime(2000);
  if (lifeAt(os).isAfter(lifeAt(settings))) settings['life'] = os['life'];
  final sa = DateTime.tryParse('${settings['sitAt'] ?? ''}'), sb = DateTime.tryParse('${os['sitAt'] ?? ''}');
  if (sb != null && (sa == null || sb.isAfter(sa))) settings['sitAt'] = os['sitAt'];
  if (os['onboarded'] == true) settings['onboarded'] = true;
  // Program başlangıcı: en son "bugün başla" denilen gün geçerli.
  final da = DateTime.tryParse('${settings['sd'] ?? ''}'), db = DateTime.tryParse('${os['sd'] ?? ''}');
  if (db != null && (da == null || db.isAfter(da))) settings['sd'] = os['sd'];

  final out = <String, dynamic>{
    ...older,
    ...newer,
    'settings': settings,
    'progress': prog,
    'tasks': byId('tasks', doneWins),
    'in': byId('in', (n, o) => n),
    'logs': byId('logs', (n, o) => n),
    'exams': byId('exams', (n, o) => n),
    'sx': byId('sx', (n, o) => n),
    'hw': byId('hw', doneWins),
    'spl': byId('spl', (n, o) => n),
    'bdy': byId('bdy', (n, o) => n),
    'sh': byId('sh', (n, o) => n),
    'cl': byId('cl', (n, o) => n),
    'school': school,
    if (del.isNotEmpty) 'del': del,
  };
  if (del.isEmpty) out.remove('del');
  // Kronometre: en son dokunulan cihazınki (bitirilip sıfırlanan süre geri gelmesin).
  DateTime swt(Map<String, dynamic> m) => DateTime.tryParse('${m['swt'] ?? ''}') ?? DateTime(2000);
  final swFrom = swt(older).isAfter(swt(newer)) ? older : newer;
  out.remove('sw');
  out.remove('swt');
  if (swFrom['sw'] != null) out['sw'] = swFrom['sw'];
  if (swFrom['swt'] != null) out['swt'] = swFrom['swt'];
  // Yanlış kontrolü: kayıt kimliğine göre birleşir, en son değiştirilen kalır; silinen kayıtlarınki düşer.
  final rv = <String, dynamic>{};
  DateTime rat(Map m) => DateTime.tryParse('${m['at'] ?? ''}') ?? DateTime(2000);
  for (final m in [older, newer]) {
    for (final e in ((m['rv'] ?? const <String, dynamic>{}) as Map).entries) {
      final k = '${e.key}';
      if (del.containsKey(k)) continue;
      final v = Map<String, dynamic>.from(e.value as Map);
      final cur = rv[k] as Map?;
      if (cur == null || !rat(cur).isAfter(rat(v))) rv[k] = v;
    }
  }
  out.remove('rv');
  if (rv.isNotEmpty) out['rv'] = rv;
  // Güne özel hedefler birleşir (yeni cihazınki üstün).
  final dt = {...((older['dt'] ?? const {}) as Map), ...((newer['dt'] ?? const {}) as Map)};
  out.remove('dt');
  if (dt.isNotEmpty) out['dt'] = dt;
  out['savedAt'] = (aNewer ? at(a) : at(b)).toIso8601String();
  return out;
}

/// İçerik aynı mı ('savedAt' hariç).
bool sameBackup(Map<String, dynamic> a, Map<String, dynamic> b) {
  String c(Map<String, dynamic> m) => jsonEncode(_canon(Map<String, dynamic>.from(m)..remove('savedAt')));
  return c(a) == c(b);
}

dynamic _canon(dynamic v) {
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return {
      for (final k in keys)
        if (!(v[k] == null || (v[k] is List && (v[k] as List).isEmpty) || (v[k] is Map && (v[k] as Map).isEmpty))) k: _canon(v[k]),
    };
  }
  if (v is List) return [for (final x in v) _canon(x)];
  return v;
}
