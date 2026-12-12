import 'dart:js_interop';

@JS('cakirSpeech')
external _Speech? get _speech;

extension type _Speech(JSObject _) implements JSObject {
  external bool supported();
  external bool start(JSFunction onText, JSFunction onEnd);
  external void stop();
}

bool speechSupported() {
  try {
    return _speech?.supported() ?? false;
  } catch (_) {
    return false;
  }
}

bool speechStart(void Function(String text) onText, void Function(String error) onEnd) {
  try {
    return _speech?.start(
          ((JSString t) => onText(t.toDart)).toJS,
          ((JSString e) => onEnd(e.toDart)).toJS,
        ) ??
        false;
  } catch (_) {
    return false;
  }
}

void speechStop() {
  try {
    _speech?.stop();
  } catch (_) {}
}
