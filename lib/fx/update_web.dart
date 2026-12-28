import 'dart:js_interop';

@JS('cakirUpdate')
external JSPromise<JSBoolean>? _update();

/// Sunucuda yeni sürüm varsa sayfayı onunla yeniden açar (true döner).
Future<bool> checkWebUpdate() async {
  try {
    final p = _update();
    if (p == null) return false;
    return (await p.toDart).toDart;
  } catch (_) {
    return false;
  }
}
