import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;

/// Plotter Studio (aynı repodaki GRBL/FluidNC pen plotter G-code stüdyosu) bağlantısı.
///
/// ÇAKIR metni `#cakir=<base64url JSON>` ile Plotter Studio'ya gönderir; Plotter Studio
/// açılınca yeni bir çizimde metni el yazısı fontuyla, A4'e sığacak şekilde yerleştirir.
/// Oradan G-code üretilir, süre hesaplanır ve makineye gönderilir.
const plotterStudioUrl = 'https://15875of-a11y.github.io/CAKIR/';

/// Elle yazıya göre A4 sayfa tahmini (6 mm yazı, ~%76 satır genişliği → sayfa başı ~1100 karakter).
int plotterPages(String text) => text.trim().isEmpty ? 0 : (text.length / 1100).ceil();

/// Tahmini çizim süresi (dakika): el yazısında karakter başı ~1,1 sn (kalem kaldırmalar dahil).
int plotterMinutes(String text) => (text.replaceAll(RegExp(r'\s'), '').length * 1.1 / 60).ceil();

Uri plotterUri({required String name, required String text, double size = 6, int jitter = 30}) {
  final payload = base64Url.encode(utf8.encode(jsonEncode({'name': name, 'text': text, 'size': size, 'jitter': jitter})));
  // Web'de ÇAKIR /CAKIR/cakir/ altında; Plotter Studio bir üst klasörde (aynı site).
  final base = kIsWeb && Uri.base.path.contains('/cakir/') ? Uri.base.resolve('../') : Uri.parse(plotterStudioUrl);
  return Uri.parse('${base.scheme}://${base.authority}${base.path}#cakir=${payload.replaceAll('=', '')}');
}

/// Plotter'a uygun işler: performans, proje, el yazısıyla teslim edilen ödevler.
bool isPlotterKind(String kind) => kind == 'Performans' || kind == 'Proje';
