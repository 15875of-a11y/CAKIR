import 'dart:js_interop';

@JS('cakirScreen')
external _Screen? get _screen;

extension type _Screen(JSObject _) implements JSObject {
  external bool wake(bool on);
  external void full(bool on);
}

void screenWake(bool on) {
  try {
    _screen?.wake(on);
  } catch (_) {}
}

void screenFull(bool on) {
  try {
    _screen?.full(on);
  } catch (_) {}
}
