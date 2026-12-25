import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('cakirSoru')
external _Soru? get _soru;

extension type _Soru(JSObject _) implements JSObject {
  external JSPromise<JSString> split(JSUint8Array bytes, JSString mime, JSNumber sens, JSBoolean reuse);
  external JSPromise<JSBoolean> prepare();
  external JSString ttsState();
  external JSNumber ttsProgress();
  external JSPromise<JSString> synth(JSString text, JSNumber speed);
  external JSPromise<JSBoolean> play(JSString url);
  external void stop();
  external void pause();
  external void resume();
  external void revoke(JSString url);
  external JSPromise<JSBoolean> save(JSString key, JSString json);
  external JSPromise<JSString?> load(JSString key);
  external JSPromise<JSBoolean> remove(JSString key);
  external JSPromise<JSString> keys();
  external JSBoolean hasKey();
  external JSBoolean setKey(JSString key);
  external JSBoolean clearKey();
  external JSPromise<JSString> geminiSolve(JSString prompt, JSString image);
  external JSBoolean unlockAudio();
  external JSPromise<JSString> videoMake(JSString scene, JSString image, JSString key);
  external JSPromise<JSBoolean> videoHas(JSString key);
  external JSPromise<JSBoolean> videoShow(JSString key, JSString name);
  external JSPromise<JSBoolean> videoRemove(JSString key);
}

bool soruSupported() => _soru != null;

Future<String?> soruSplit(Uint8List bytes, String mime, double sens, {bool reuse = false}) async {
  try {
    return (await _soru!.split(bytes.toJS, mime.toJS, sens.toJS, reuse.toJS).toDart).toDart;
  } catch (_) {
    return null;
  }
}

Future<bool> soruPrepare() async {
  try {
    return (await _soru!.prepare().toDart).toDart;
  } catch (_) {
    return false;
  }
}

String soruTtsState() {
  try {
    return _soru?.ttsState().toDart ?? 'idle';
  } catch (_) {
    return 'error';
  }
}

double soruTtsProgress() {
  try {
    return _soru?.ttsProgress().toDartDouble ?? 0;
  } catch (_) {
    return 0;
  }
}

Future<String?> soruSynth(String text, double speed) async {
  try {
    return (await _soru!.synth(text.toJS, speed.toJS).toDart).toDart;
  } catch (_) {
    return null;
  }
}

Future<bool> soruPlay(String url) async {
  try {
    return (await _soru!.play(url.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

void soruStop() {
  try {
    _soru?.stop();
  } catch (_) {}
}

void soruPause() {
  try {
    _soru?.pause();
  } catch (_) {}
}

void soruResume() {
  try {
    _soru?.resume();
  } catch (_) {}
}

void soruRevoke(String url) {
  try {
    _soru?.revoke(url.toJS);
  } catch (_) {}
}

Future<bool> soruSave(String key, String json) async {
  try {
    return (await _soru!.save(key.toJS, json.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<String?> soruLoad(String key) async {
  try {
    return (await _soru!.load(key.toJS).toDart)?.toDart;
  } catch (_) {
    return null;
  }
}

Future<bool> soruRemove(String key) async {
  try {
    return (await _soru!.remove(key.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<List<String>> soruKeys() async {
  try {
    final s = (await _soru!.keys().toDart).toDart;
    return [for (final k in jsonDecode(s) as List) '$k'];
  } catch (_) {
    return const [];
  }
}

bool soruHasKey() {
  try {
    return _soru?.hasKey().toDart ?? false;
  } catch (_) {
    return false;
  }
}

bool soruSetKey(String key) {
  try {
    return _soru?.setKey(key.toJS).toDart ?? false;
  } catch (_) {
    return false;
  }
}

bool soruClearKey() {
  try {
    return _soru?.clearKey().toDart ?? false;
  } catch (_) {
    return false;
  }
}

Future<String> soruGemini(String prompt, String imageDataUrl) async {
  try {
    return (await _soru!.geminiSolve(prompt.toJS, imageDataUrl.toJS).toDart).toDart;
  } catch (e) {
    return jsonEncode({'error': 'js', 'message': '$e'});
  }
}

void soruUnlockAudio() {
  try {
    _soru?.unlockAudio();
  } catch (_) {}
}

Future<String> soruVideoMake(String sceneJson, String imageDataUrl, String key) async {
  try {
    return (await _soru!.videoMake(sceneJson.toJS, imageDataUrl.toJS, key.toJS).toDart).toDart;
  } catch (e) {
    return jsonEncode({'ok': false, 'error': '$e'});
  }
}

Future<bool> soruVideoHas(String key) async {
  try {
    return (await _soru!.videoHas(key.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> soruVideoShow(String key, String name) async {
  try {
    return (await _soru!.videoShow(key.toJS, name.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> soruVideoRemove(String key) async {
  try {
    return (await _soru!.videoRemove(key.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}
