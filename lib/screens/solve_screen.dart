import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fx/files.dart';
import '../fx/soru.dart';
import '../solution.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

// ---------------------------------------------------------------------------
// Veri
// ---------------------------------------------------------------------------

class SolveItem {
  SolveItem(this.p, this.url, this.w, this.h);
  final int p, w, h;
  final String url; // data:image/jpeg;base64,…
  Uint8List? _bytes;
  Uint8List get bytes => _bytes ??= base64Decode(url.substring(url.indexOf(',') + 1));

  factory SolveItem.fromJson(Map<String, dynamic> j) => SolveItem(j['p'] as int, j['url'] as String, j['w'] as int, j['h'] as int);
  Map<String, dynamic> toJson() => {'p': p, 'url': url, 'w': w, 'h': h};
}

class SolveSet {
  SolveSet({required this.id, required this.name, required this.created, required this.items, this.pages = 1, Map<int, String>? raw, Map<int, String>? vraw})
      : raw = raw ?? {},
        vraw = vraw ?? {};
  final String id;
  String name;
  final DateTime created;
  final List<SolveItem> items;
  int pages;

  /// Soru numarası (1'den) → o sorunun çözüm metni.
  final Map<int, String> raw;

  /// Soru numarası → Gemini'nin video senaryosu (JSON metni).
  final Map<int, String> vraw;

  String videoKey(int n) => 'vid:$id:$n';

  /// Sorular yeniden bölünür/silinirse eski çözümler ve videolar geçersiz olur.
  Future<void> forgetSolutions(int oldCount) async {
    raw.clear();
    vraw.clear();
    for (var n = 1; n <= oldCount; n++) {
      await soruVideoRemove(videoKey(n));
    }
  }

  Solution? solutionOf(int n) {
    final t = raw[n];
    if (t == null) return null;
    final m = parseSolutions('SORU $n\n$t');
    return m[n];
  }

  int get solved => [for (var i = 1; i <= items.length; i++) if (solutionOf(i)?.ok ?? false) i].length;

  factory SolveSet.fromJson(Map<String, dynamic> j) => SolveSet(
        id: j['id'],
        name: j['name'],
        created: DateTime.parse(j['created']),
        pages: (j['pages'] ?? 1) as int,
        items: [for (final x in j['items'] as List) SolveItem.fromJson(x as Map<String, dynamic>)],
        raw: {for (final e in ((j['raw'] ?? const {}) as Map).entries) int.parse(e.key as String): e.value as String},
        vraw: {for (final e in ((j['vraw'] ?? const {}) as Map).entries) int.parse(e.key as String): e.value as String},
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'created': created.toIso8601String(),
        'pages': pages,
        'items': [for (final x in items) x.toJson()],
        'raw': {for (final e in raw.entries) '${e.key}': e.value},
        if (vraw.isNotEmpty) 'vraw': {for (final e in vraw.entries) '${e.key}': e.value},
      };

  Future<bool> save() => soruSave('set:$id', jsonEncode(toJson()));
}

Future<List<SolveSet>> loadSets() async {
  final out = <SolveSet>[];
  for (final k in await soruKeys()) {
    if (!k.startsWith('set:')) continue;
    final j = await soruLoad(k);
    if (j == null) continue;
    try {
      out.add(SolveSet.fromJson(jsonDecode(j) as Map<String, dynamic>));
    } catch (_) {}
  }
  out.sort((a, b) => b.created.compareTo(a.created));
  return out;
}

/// Metindeki çözümleri sete dağıtır; kaç soruya çözüm eklendiğini döner.
int applySolutions(SolveSet set, String text, {int? only}) {
  var m = parseSolutions(text);
  if (only != null && m.length == 1 && !m.containsKey(only)) m = {only: m.values.first};
  var n = 0;
  final t = text.replaceAll('\r', '');
  final heads = RegExp(r'^\s*\**\s*soru\s*(\d+)', multiLine: true, caseSensitive: false).allMatches(t).toList();
  for (final e in m.entries) {
    if (e.key < 1 || e.key > set.items.length) continue;
    // Ham bloğu sakla: o sorunun başlığından bir sonrakine kadar.
    String block = t;
    for (var i = 0; i < heads.length; i++) {
      if (int.parse(heads[i].group(1)!) != e.key) continue;
      block = t.substring(heads[i].end, i + 1 < heads.length ? heads[i + 1].start : t.length);
    }
    set.raw[e.key] = block.trim();
    n++;
  }
  return n;
}

// ---------------------------------------------------------------------------
// Video çözüm akışı
// ---------------------------------------------------------------------------

/// Dokunulduğu anda çağır (iPhone'da sesi ancak dokunma açar), sonra [makeVideoFlow].
void videoTap(BuildContext context, SolveSet set, int index, {VoidCallback? onDone}) {
  soruUnlockAudio();
  makeVideoFlow(context, set, index).then((_) => onDone?.call());
}

Future<void> makeVideoFlow(BuildContext context, SolveSet set, int index, {bool remake = false}) async {
  if (!soruSupported()) {
    toast(context, 'Video çözüm tarayıcıda çalışır (Safari / Chrome).');
    return;
  }
  final n = index + 1;
  final vkey = set.videoKey(n);
  if (!remake && await soruVideoHas(vkey)) {
    await soruVideoShow(vkey, 'soru-$n');
    return;
  }
  if (!context.mounted) return;
  var text = remake ? null : set.vraw[n];
  if (text != null && parseVideoScript(text) == null) text = null;
  if (text == null) {
    if (!soruHasKey()) {
      final how = await showGeminiKeySheet(context);
      if (how == null || !context.mounted) return;
      if (how == 'paste') {
        text = await _pasteScriptSheet(context, set, index);
        if (text == null || !context.mounted) return;
      }
    }
    if (text == null) {
      final res = await _busy(context, 'Gemini soruyu çözüyor…', soruGemini(videoPrompt(), set.items[index].url));
      if (!context.mounted) return;
      final j = jsonDecode(res) as Map<String, dynamic>;
      if (j['error'] != null) {
        final e = j['error'];
        final msg = switch (e) {
          'badkey' => 'Gemini anahtarı geçersiz görünüyor. Anahtarı yeniden gir.',
          'quota' => 'Gemini\'nin ücretsiz kotası doldu. Biraz sonra tekrar dene.',
          'net' => 'İnternet bağlantısı yok gibi. Tekrar dene.',
          'empty' => 'Gemini cevap vermedi. Görsel net mi? Tekrar dene.',
          _ => 'Gemini hatası (${j['status'] ?? e}). ${j['message'] ?? ''}',
        };
        if (e == 'badkey') soruClearKey();
        toast(context, msg);
        return;
      }
      text = j['text'] as String;
    }
  }
  final script = parseVideoScript(text);
  if (script == null) {
    toast(context, 'Çözümü video senaryosuna çeviremedim. Bir kez daha dene.');
    return;
  }
  set.vraw[n] = text;
  await set.save();
  final r = jsonDecode(await soruVideoMake(jsonEncode(script.toScene(n)), set.items[index].url, vkey)) as Map<String, dynamic>;
  if (!context.mounted) return;
  if (r['ok'] != true) {
    toast(context, 'Video yapılamadı: ${r['error']}');
    return;
  }
  await soruVideoShow(vkey, 'soru-$n');
}

Future<T> _busy<T>(BuildContext context, String text, Future<T> job) async {
  var open = true;
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(child: Text(text)),
        ]),
      ),
    ),
  ).then((_) => open = false);
  try {
    return await job;
  } finally {
    if (open && context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

/// Gemini anahtarı: yalnızca bu cihazın tarayıcısında saklanır. Dönüş: 'key', 'paste' ya da null.
Future<String?> showGeminiKeySheet(BuildContext context, {String purpose = 'Video çözüm'}) {
  final ctrl = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      final p = Palette.of(c);
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('$purpose için Gemini', style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            '${purpose == 'Video çözüm' ? 'Soruyu Gemini çözer, ÇAKIR videoya çevirir.' : 'Soruları Gemini hazırlar, ÇAKIR çözdüklerine göre seviyeni ayarlar.'} Bunun için ücretsiz bir Gemini anahtarı gerekiyor (bir kez):\n'
            '1) "Ücretsiz anahtar al"a dokun, Google hesabınla gir.\n'
            '2) "Create API key" de, çıkan anahtarı kopyala.\n'
            '3) Buraya yapıştır.',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Ücretsiz anahtar al'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(hintText: 'Gemini API anahtarı (AIza…)', prefixIcon: Icon(Icons.key_rounded)),
          ),
          const SizedBox(height: 6),
          Text('🔒 Anahtar yalnızca bu cihazda saklanır; buluta ya da başka bir yere gönderilmez. Kimseyle paylaşma.',
              style: TextStyle(color: p.faint, fontSize: 12)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              final k = ctrl.text.trim();
              if (k.length < 20) {
                toast(c, 'Anahtar çok kısa görünüyor');
                return;
              }
              soruSetKey(k);
              Navigator.pop(c, 'key');
            },
            icon: const Icon(Icons.check_rounded),
            label: const Text('Kaydet ve devam et'),
          ),
          TextButton(onPressed: () => Navigator.pop(c, 'paste'), child: const Text('Anahtarsız: Gemini sitesinden kopyala-yapıştır')),
        ])),
      );
    },
  );
}

Future<String?> _pasteScriptSheet(BuildContext context, SolveSet set, int index) {
  final ctrl = TextEditingController();
  final n = index + 1;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      final p = Palette.of(c);
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('$n. soru için video senaryosu', style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text('1) Görseli kaydet  2) İstemi kopyala  3) Gemini\'de görseli ekleyip istemi yapıştır  4) Gelen cevabın tamamını buraya yapıştır.',
              style: TextStyle(color: p.muted, fontSize: 13, height: 1.4)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => fileDownload(set.items[index].bytes, 'soru-$n.jpg'),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Görseli kaydet'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: videoPrompt(forPaste: true)));
                if (c.mounted) toast(c, 'İstem kopyalandı');
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('İstemi kopyala'),
            ),
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/app'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Gemini\'yi aç'),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(controller: ctrl, minLines: 5, maxLines: 12, decoration: const InputDecoration(hintText: '{ "konu": …, "adimlar": [ … ] }')),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              if (parseVideoScript(ctrl.text) == null) {
                toast(c, 'Bu metinde video senaryosu bulamadım. Gemini\'nin cevabının tamamını yapıştır.');
                return;
              }
              Navigator.pop(c, ctrl.text);
            },
            icon: const Icon(Icons.movie_creation_rounded),
            label: const Text('Videoyu yap'),
          ),
        ])),
      );
    },
  );
}

const _cream = Color(0xFFECE7DC);
const _ink = Color(0xFF3A3634);
const _bordo = Color(0xFF8A4E44);
const _red = Color(0xFFD5433C);
const _blue = Color(0xFF3D74C5);
const _greyInk = Color(0xFF9A928A);

// ---------------------------------------------------------------------------
// Sekme: yükle, setler
// ---------------------------------------------------------------------------

class SolveScreen extends StatefulWidget {
  const SolveScreen({super.key});

  @override
  State<SolveScreen> createState() => _SolveScreenState();
}

class _SolveScreenState extends State<SolveScreen> {
  List<SolveSet>? sets;
  bool busy = false;
  String busyText = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final x = await loadSets();
    if (mounted) setState(() => sets = x);
  }

  Future<void> _upload({required bool photo}) async {
    if (!soruSupported()) {
      toast(context, 'Bu bölüm tarayıcıda çalışır (Safari / Chrome).');
      return;
    }
    List<PlatformFile> files;
    try {
      files = photo
          ? await FilePicker.pickFiles(type: FileType.image)
          : await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp']);
    } catch (e) {
      if (mounted) toast(context, 'Dosya seçilemedi: $e');
      return;
    }
    if (files.isEmpty || !mounted) return;
    final f = files.first;
    final name = f.name;
    final lower = name.toLowerCase();
    final mime = lower.endsWith('.pdf')
        ? 'application/pdf'
        : lower.endsWith('.png')
            ? 'image/png'
            : lower.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';
    setState(() {
      busy = true;
      busyText = mime.contains('pdf') ? 'Sayfalar okunuyor, sorular ayrılıyor…' : 'Fotoğraftaki sorular ayrılıyor…';
    });
    final bytes = await f.readAsBytes();
    final res = await soruSplit(bytes, mime, 0.5);
    if (!mounted) return;
    setState(() => busy = false);
    if (res == null) {
      toast(context, 'Dosya okunamadı. İnternet bağlantını kontrol edip tekrar dene.');
      return;
    }
    final j = jsonDecode(res) as Map<String, dynamic>;
    final items = [for (final x in j['items'] as List) SolveItem.fromJson(x as Map<String, dynamic>)];
    if (items.isEmpty) {
      toast(context, 'Soru bulamadım. Daha net, düz bir fotoğraf dene.');
      return;
    }
    final set = SolveSet(
      id: newId(),
      name: name.replaceAll(RegExp(r'\.(pdf|jpe?g|png|webp|heic)$', caseSensitive: false), ''),
      created: DateTime.now(),
      items: items,
      pages: (j['total'] ?? 1) as int,
    );
    await set.save();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SolveSetScreen(set: set, bytes: bytes, mime: mime)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final list = sets;
    return Stack(children: [
      SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
              children: [
                Text('SORU ÇÖZÜM', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1.2)),
                const SizedBox(height: 4),
                Text('Sesli soru çözümü', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('PDF ya da fotoğraf yükle; soruları tek tek ayırırım, sayarım. Çözümü sakin bir sesle, adım adım anlatırım.',
                    style: TextStyle(color: p.muted, fontSize: 14, height: 1.4)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _cream,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Icon(Icons.document_scanner_outlined, color: _bordo, size: 34),
                    const SizedBox(height: 8),
                    const Text('Soruları yükle', textAlign: TextAlign.center, style: TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 18)),
                    const SizedBox(height: 4),
                    const Text('Test kitabı sayfası, deneme PDF\'i ya da defterden çektiğin fotoğraf.',
                        textAlign: TextAlign.center, style: TextStyle(color: _greyInk, fontSize: 13)),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _bordo, foregroundColor: Colors.white, minimumSize: const Size(0, 48)),
                          onPressed: busy ? null : () => _upload(photo: false),
                          icon: const Icon(Icons.picture_as_pdf_rounded),
                          label: const Text('PDF / dosya'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _ink, foregroundColor: Colors.white, minimumSize: const Size(0, 48)),
                          onPressed: busy ? null : () => _upload(photo: true),
                          icon: const Icon(Icons.photo_camera_rounded),
                          label: const Text('Fotoğraf'),
                        ),
                      ),
                    ]),
                  ]),
                ),
                const SizedBox(height: 10),
                _KeyRow(onChanged: () => setState(() {})),
                const SizedBox(height: 14),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Nasıl çalışır?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 10),
                    for (final (i, t, d) in [
                      (1, 'Yükle', 'Sorular tek tek kesilir, numaralanır, kaç soru olduğu yazılır.'),
                      (2, 'Video çözüm', 'Soruya dokun, "Video çözüm"e bas: Gemini çözer, ÇAKIR şekli çizip sakin bir sesle anlatan MP4 video yapar.'),
                      (3, 'İzle, kaydet', 'Videoyu izle; "Kaydet / Paylaş" ile Fotoğraflar\'a kaydet. Ses tamamen cihazında üretilir.'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          CircleAvatar(radius: 13, backgroundColor: p.accent.withValues(alpha: 0.2), child: Text('$i', style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 13))),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(d, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35)),
                            ]),
                          ),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 18),
                if (list == null)
                  const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
                else if (list.isNotEmpty) ...[
                  Text('YÜKLEDİKLERİN', style: TextStyle(color: p.muted, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1)),
                  const SizedBox(height: 8),
                  for (final s in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Panel(
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SolveSetScreen(set: s)));
                          _reload();
                        },
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Row(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              color: Colors.white,
                              width: 54,
                              height: 54,
                              child: Image.memory(s.items.first.bytes, fit: BoxFit.cover, alignment: Alignment.topCenter),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text('${s.items.length} soru • ${s.solved} çözüm hazır • ${relativeDay(s.created)}',
                                  style: TextStyle(color: p.muted, fontSize: 12.5)),
                            ]),
                          ),
                          IconButton(
                            tooltip: 'Sil',
                            icon: Icon(Icons.delete_outline_rounded, color: p.faint),
                            onPressed: () async {
                              await s.forgetSolutions(s.items.length);
                              await soruRemove('set:${s.id}');
                              _reload();
                            },
                          ),
                        ]),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      if (busy)
        Positioned.fill(
          child: ColoredBox(
            color: Colors.black54,
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 14),
                Text(busyText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Set: sorular, istem, yapıştır
// ---------------------------------------------------------------------------

class SolveSetScreen extends StatefulWidget {
  const SolveSetScreen({super.key, required this.set, this.bytes, this.mime});
  final SolveSet set;
  final Uint8List? bytes;
  final String? mime;

  @override
  State<SolveSetScreen> createState() => _SolveSetScreenState();
}

class _SolveSetScreenState extends State<SolveSetScreen> {
  late final set = widget.set;
  double sens = 0.5;
  bool splitting = false;

  @override
  void initState() {
    super.initState();
    // Tek soruluk fotoğrafta ızgarayı atla, doğrudan soruyu aç
    if (widget.bytes != null && set.items.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(0);
      });
    }
  }

  Future<void> _resplit(double v) async {
    if (widget.bytes == null) return;
    setState(() => splitting = true);
    final res = await soruSplit(widget.bytes!, widget.mime ?? 'application/pdf', v, reuse: true);
    if (!mounted) return;
    setState(() => splitting = false);
    if (res == null) return;
    final j = jsonDecode(res) as Map<String, dynamic>;
    final items = [for (final x in j['items'] as List) SolveItem.fromJson(x as Map<String, dynamic>)];
    if (items.isEmpty) return;
    await set.forgetSolutions(set.items.length);
    setState(() {
      set.items
        ..clear()
        ..addAll(items);
    });
    await set.save();
  }

  Future<void> _paste({int? only}) async {
    final ctrl = TextEditingController();
    final clip = await Clipboard.getData('text/plain');
    if (clip?.text != null && RegExp(r'ADIM\s*:', caseSensitive: false).hasMatch(clip!.text!)) ctrl.text = clip.text!;
    if (!mounted) return;
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(only == null ? 'Çözümleri yapıştır' : '$only. sorunun çözümünü yapıştır', style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('Gemini\'nin cevabını olduğu gibi yapıştır. "SORU 1, SORU 2…" başlıklarına göre sorulara dağıtırım.',
              style: TextStyle(color: Palette.of(c).muted, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(controller: ctrl, minLines: 6, maxLines: 14, decoration: const InputDecoration(hintText: 'SORU 1\nCEVAP: C\nADIM: … | …')),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: () => Navigator.pop(c, ctrl.text), icon: const Icon(Icons.check_rounded), label: const Text('Ekle')),
        ])),
      ),
    );
    if (text == null || text.trim().isEmpty || !mounted) return;
    final n = applySolutions(set, text, only: only);
    await set.save();
    if (!mounted) return;
    setState(() {});
    toast(context, n == 0 ? 'Çözüm bulamadım. Metin "ADIM: … | …" satırları içermeli.' : '$n sorunun çözümü eklendi');
  }

  void _open(int i) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => QuestionPlayer(set: set, index: i, onPaste: (n) async {
          await _paste(only: n);
        }),
      )).then((_) => setState(() {}));

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final n = set.items.length;
    final wide = MediaQuery.sizeOf(context).width > 700;
    return Scaffold(
      appBar: AppBar(title: Text(set.name, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Row(children: [
            Text('$n', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: p.accent, height: 1)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('soru buldum', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('${set.pages} sayfa • ${set.solved} çözüm hazır', style: TextStyle(color: p.muted, fontSize: 13)),
              ]),
            ),
          ]),
          if (widget.bytes != null) ...[
            const SizedBox(height: 10),
            Text('Yanlış bölündüyse ayarla:', style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
            Row(children: [
              const Text('Az böl', style: TextStyle(fontSize: 12)),
              Expanded(
                child: Slider(
                  value: sens,
                  divisions: 8,
                  onChanged: splitting ? null : (v) => setState(() => sens = v),
                  onChangeEnd: _resplit,
                ),
              ),
              const Text('Çok böl', style: TextStyle(fontSize: 12)),
            ]),
          ],
          const SizedBox(height: 8),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Çözümleri al (ücretsiz)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 4),
              Text('1) İstemi kopyala  2) Gemini\'yi aç, bu dosyayı ekle, istemi yapıştır  3) Gelen cevabı kopyalayıp buraya yapıştır.',
                  style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.4)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: solvePrompt(n)));
                    if (context.mounted) toast(context, 'İstem kopyalandı ($n soru)');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('İstemi kopyala'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => launchUrl(Uri.parse('https://gemini.google.com/app'), mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Gemini\'yi aç'),
                ),
                FilledButton.icon(
                  onPressed: () => _paste(),
                  icon: const Icon(Icons.content_paste_rounded, size: 18),
                  label: const Text('Çözümleri yapıştır'),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          if (splitting) const LinearProgressIndicator(),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: n,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: wide ? 3 : 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.82),
            itemBuilder: (c, i) {
              final it = set.items[i];
              final ok = set.solutionOf(i + 1)?.ok ?? false;
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _open(i),
                onLongPress: () async {
                  final del = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text('${i + 1}. parçayı sil?'),
                      content: const Text('Soru değilse (başlık, açıklama) silebilirsin. Numaralar kayar.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
                        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
                      ],
                    ),
                  );
                  if (del == true) {
                    await set.forgetSolutions(set.items.length);
                    setState(() => set.items.removeAt(i));
                    await set.save();
                  }
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: ok ? p.success.withValues(alpha: 0.6) : p.border),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(8)),
                        child: Text('${i + 1}', style: TextStyle(color: p.bg, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 6),
                      Text('s.${it.p}', style: TextStyle(color: p.faint, fontSize: 11)),
                      const Spacer(),
                      Icon(ok ? Icons.play_circle_fill_rounded : Icons.hourglass_empty_rounded, size: 18, color: ok ? p.success : p.faint),
                    ]),
                    const SizedBox(height: 6),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(color: Colors.white, child: Image.memory(it.bytes, fit: BoxFit.contain, alignment: Alignment.topCenter)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(ok ? 'Sesli çözüm hazır' : 'Çözüm bekleniyor',
                        style: TextStyle(fontSize: 11.5, color: ok ? p.success : p.muted, fontWeight: FontWeight.w700)),
                  ]),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Text('Uzun basarak soru olmayan parçayı silebilirsin.', style: TextStyle(color: p.faint, fontSize: 12)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Oynatıcı: krem tahta, sakin ses, adım adım
// ---------------------------------------------------------------------------

class QuestionPlayer extends StatefulWidget {
  const QuestionPlayer({super.key, required this.set, required this.index, required this.onPaste});
  final SolveSet set;
  final int index;
  final Future<void> Function(int number) onPaste;

  @override
  State<QuestionPlayer> createState() => _QuestionPlayerState();
}

class _QuestionPlayerState extends State<QuestionPlayer> {
  late int index = widget.index;
  Solution? sol;
  List<String> lines = [];
  final urls = <int, String>{};
  int cur = -1; // -1: başlamadı
  bool playing = false, paused = false, preparing = false;
  double speed = 0.86;
  Timer? poll;
  double prog = 0;
  int gen = 0; // soru/hız değişince eski üretimler atılır
  bool hasVideo = false;

  Future<void> _checkVideo() async {
    final v = await soruVideoHas(widget.set.videoKey(number));
    if (mounted) setState(() => hasVideo = v);
  }

  int get number => index + 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _stop();
    for (final u in urls.values) {
      soruRevoke(u);
    }
    urls.clear();
    gen++;
    sol = widget.set.solutionOf(number);
    lines = sol == null || !sol!.ok ? [] : narration(sol!, number);
    cur = -1;
    hasVideo = false;
    _checkVideo();
  }

  @override
  void dispose() {
    _stop();
    poll?.cancel();
    for (final u in urls.values) {
      soruRevoke(u);
    }
    super.dispose();
  }

  void _stop() {
    playing = false;
    paused = false;
    soruStop();
  }

  Future<String?> _url(int i, int g) async {
    if (urls[i] != null) return urls[i];
    final u = await soruSynth(lines[i], speed);
    if (g != gen) {
      if (u != null) soruRevoke(u);
      return null;
    }
    if (u != null) urls[i] = u;
    return u;
  }

  Future<void> _play({int from = 0}) async {
    if (lines.isEmpty) return;
    final g = ++gen;
    for (final u in urls.values) {
      soruRevoke(u);
    }
    urls.clear();
    if (soruTtsState() != 'ready') {
      setState(() => preparing = true);
      poll = Timer.periodic(const Duration(milliseconds: 300), (_) {
        if (mounted) setState(() => prog = soruTtsProgress());
      });
      final ok = await soruPrepare();
      poll?.cancel();
      if (!mounted) return;
      setState(() => preparing = false);
      if (!ok) {
        toast(context, 'Ses motoru indirilemedi. İnternete bağlıyken bir kez açman gerekiyor.');
        return;
      }
    }
    setState(() {
      playing = true;
      paused = false;
    });
    for (var i = from; i < lines.length; i++) {
      if (!mounted || g != gen || !playing) return;
      setState(() => cur = i);
      final u = await _url(i, g);
      // bir sonrakini şimdiden hazırla
      if (i + 1 < lines.length) unawaited(_url(i + 1, g));
      if (u == null || !mounted || g != gen || !playing) return;
      final ok = await soruPlay(u);
      if (!ok || g != gen || !playing) return;
      await Future.delayed(const Duration(milliseconds: 350));
    }
    if (mounted && g == gen) setState(() => playing = false);
  }

  void _toggle() {
    if (!playing) {
      _play(from: cur < 0 || cur >= lines.length - 1 ? 0 : cur);
      return;
    }
    setState(() => paused = !paused);
    paused ? soruPause() : soruResume();
  }

  void _jump(int d) {
    final to = (cur < 0 ? 0 : cur) + d;
    if (to < 0 || to >= lines.length) return;
    _stop();
    gen++;
    setState(() => cur = to);
    _play(from: to);
  }

  void _goQuestion(int d) {
    final to = index + d;
    if (to < 0 || to >= widget.set.items.length) return;
    setState(() {
      index = to;
      _load();
    });
  }

  /// Ekranda gösterilecek: giriş / adım / cevap / kural.
  Widget _board() {
    final s = sol!;
    final nSteps = s.steps.length;
    final c = cur < 0 ? 0 : cur;
    final done = <Widget>[];
    for (var k = 0; k < nSteps && k + 1 < c; k++) {
      done.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(s.steps[k].screen, textAlign: TextAlign.center, style: const TextStyle(color: _greyInk, fontSize: 15)),
      ));
    }
    Widget main;
    if (c == 0) {
      main = Text('$number. soru', key: const ValueKey('intro'), style: const TextStyle(color: _ink, fontSize: 30, fontWeight: FontWeight.w800));
    } else if (c <= nSteps) {
      final st = s.steps[c - 1];
      main = Column(key: ValueKey('s$c'), children: [
        Text('ADIM $c / $nSteps', style: const TextStyle(color: _bordo, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
        const SizedBox(height: 8),
        Text(st.screen, textAlign: TextAlign.center, style: const TextStyle(color: _ink, fontSize: 28, fontWeight: FontWeight.w700, height: 1.25)),
      ]);
    } else if (c == nSteps + 1 && s.answer.isNotEmpty) {
      main = Container(
        key: const ValueKey('ans'),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: BoxDecoration(border: Border.all(color: _red, width: 2.5), borderRadius: BorderRadius.circular(14)),
        child: Text('Cevap: ${s.answer}', style: const TextStyle(color: _red, fontSize: 34, fontWeight: FontWeight.w800)),
      );
    } else {
      main = Column(key: const ValueKey('rule'), children: [
        const Text('AKLINDA KALSIN', style: TextStyle(color: _blue, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
        const SizedBox(height: 8),
        Text(s.rule, textAlign: TextAlign.center, style: const TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.w700, height: 1.3)),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      ...done,
      if (done.isNotEmpty) const SizedBox(height: 10),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a), child: w)),
        child: main,
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.set.items[index];
    final s = sol;
    final total = widget.set.items.length;
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(
        backgroundColor: _cream,
        foregroundColor: _ink,
        title: Text('$number / $total', style: const TextStyle(color: _ink, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Önceki soru', onPressed: index > 0 ? () => _goQuestion(-1) : null, icon: const Icon(Icons.chevron_left_rounded)),
          IconButton(tooltip: 'Sonraki soru', onPressed: index < total - 1 ? () => _goQuestion(1) : null, icon: const Icon(Icons.chevron_right_rounded)),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(children: [
              Flexible(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10)]),
                    padding: const EdgeInsets.all(8),
                    child: InteractiveViewer(maxScale: 4, child: Image.memory(it.bytes, fit: BoxFit.contain)),
                  ),
                ),
              ),
              _videoBar(),
              Flexible(
                flex: 4,
                child: s == null || !s.ok
                    ? _noSolution()
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Center(child: SingleChildScrollView(child: _board())),
                      ),
              ),
              if (s != null && s.ok) _controls(),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _videoBar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _bordo, foregroundColor: Colors.white, minimumSize: const Size(0, 50), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              onPressed: () {
                _stop();
                videoTap(context, widget.set, index, onDone: _checkVideo);
              },
              icon: Icon(hasVideo ? Icons.play_circle_fill_rounded : Icons.movie_creation_rounded),
              label: Text(hasVideo ? 'Video çözümü izle' : 'Video çözüm oluştur'),
            ),
          ),
          if (hasVideo) ...[
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Videoyu yeniden yap',
              onPressed: () {
                _stop();
                soruUnlockAudio();
                makeVideoFlow(context, widget.set, index, remake: true).then((_) => _checkVideo());
              },
              icon: const Icon(Icons.refresh_rounded, color: _bordo),
            ),
          ],
        ]),
      );

  Widget _noSolution() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('Videoyla çözmek için yukarıdaki butona bas', textAlign: TextAlign.center, style: TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 6),
          const Text('Video istemiyorsan sadece sesli adımlar için: görseli kaydet, istemle Gemini\'ye ver, cevabı yapıştır.',
              textAlign: TextAlign.center, style: TextStyle(color: _greyInk, fontSize: 13)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            OutlinedButton.icon(
              onPressed: () async {
                await fileDownload(widget.set.items[index].bytes, 'soru-$number.jpg');
              },
              icon: const Icon(Icons.download_rounded, color: _bordo),
              label: const Text('Görseli kaydet', style: TextStyle(color: _bordo)),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: solvePrompt(1, only: number)));
                if (mounted) toast(context, 'İstem kopyalandı');
              },
              icon: const Icon(Icons.copy_rounded, color: _bordo),
              label: const Text('İstemi kopyala', style: TextStyle(color: _bordo)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _bordo, foregroundColor: Colors.white),
              onPressed: () async {
                await widget.onPaste(number);
                if (mounted) setState(_load);
              },
              icon: const Icon(Icons.content_paste_rounded),
              label: const Text('Çözümü yapıştır'),
            ),
          ]),
        ]),
      );

  Widget _controls() {
    final n = lines.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (preparing)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(children: [
              LinearProgressIndicator(value: prog <= 0 ? null : prog, color: _bordo, backgroundColor: const Color(0x22000000)),
              const SizedBox(height: 4),
              const Text('Ses motoru hazırlanıyor (ilk sefer ~36 MB, sonra cihazda kalır)…', style: TextStyle(color: _greyInk, fontSize: 12)),
            ]),
          ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < n; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == cur ? 18 : 7,
              height: 7,
              decoration: BoxDecoration(color: i <= cur ? _bordo : const Color(0x33000000), borderRadius: BorderRadius.circular(4)),
            ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          PopupMenuButton<double>(
            tooltip: 'Hız',
            initialValue: speed,
            onSelected: (v) {
              setState(() => speed = v);
              if (playing) _jump(0);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0.78, child: Text('Çok sakin')),
              PopupMenuItem(value: 0.86, child: Text('Sakin')),
              PopupMenuItem(value: 0.95, child: Text('Normal')),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(border: Border.all(color: const Color(0x33000000)), borderRadius: BorderRadius.circular(10)),
              child: Text(speed < 0.8 ? 'Çok sakin' : speed < 0.9 ? 'Sakin' : 'Normal', style: const TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ),
          const Spacer(),
          IconButton(onPressed: cur > 0 ? () => _jump(-1) : null, icon: const Icon(Icons.skip_previous_rounded, color: _ink, size: 30)),
          const SizedBox(width: 6),
          SizedBox(
            width: 64,
            height: 64,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _bordo, foregroundColor: Colors.white, shape: const CircleBorder(), padding: EdgeInsets.zero),
              onPressed: preparing ? null : _toggle,
              child: Icon(!playing || paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 34),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(onPressed: cur < n - 1 ? () => _jump(1) : null, icon: const Icon(Icons.skip_next_rounded, color: _ink, size: 30)),
          const Spacer(),
          const SizedBox(width: 80),
        ]),
      ]),
    );
  }
}


/// Gemini anahtarı durumu (yalnızca bu cihazda).
class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final has = soruHasKey();
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(children: [
        Icon(has ? Icons.verified_rounded : Icons.key_rounded, color: has ? p.success : p.muted, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(has ? 'Gemini bağlı' : 'Gemini anahtarı yok', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(has ? 'Video çözümler tek dokunuşla hazırlanır. Anahtar yalnızca bu cihazda.' : 'Video çözüm için ücretsiz anahtar ekle (1 dakika).',
                style: TextStyle(color: p.muted, fontSize: 12.5)),
          ]),
        ),
        if (has)
          TextButton(
            onPressed: () {
              soruClearKey();
              onChanged();
              toast(context, 'Anahtar bu cihazdan silindi');
            },
            child: const Text('Kaldır'),
          )
        else
          FilledButton.tonal(
            onPressed: () async {
              final r = await showGeminiKeySheet(context);
              if (r != null) onChanged();
            },
            child: const Text('Ekle'),
          ),
      ]),
    );
  }
}
