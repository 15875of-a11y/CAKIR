import 'dart:typed_data';

/// Web dışında soru bölme ve tarayıcı içi ses yok.
bool soruSupported() => false;
Future<String?> soruSplit(Uint8List bytes, String mime, double sens, {bool reuse = false}) async => null;
Future<bool> soruPrepare() async => false;
String soruTtsState() => 'idle';
double soruTtsProgress() => 0;
Future<String?> soruSynth(String text, double speed) async => null;
Future<bool> soruPlay(String url) async => false;
void soruStop() {}
void soruPause() {}
void soruResume() {}
void soruRevoke(String url) {}
Future<bool> soruSave(String key, String json) async => false;
Future<String?> soruLoad(String key) async => null;
Future<bool> soruRemove(String key) async => false;
Future<List<String>> soruKeys() async => const [];

bool soruHasKey() => false;
bool soruSetKey(String key) => false;
bool soruClearKey() => false;
Future<String> soruGemini(String prompt, String imageDataUrl) async => '{"error":"web"}';
void soruUnlockAudio() {}
Future<String> soruVideoMake(String sceneJson, String imageDataUrl, String key) async => '{"ok":false,"error":"web"}';
Future<bool> soruVideoHas(String key) async => false;
Future<bool> soruVideoShow(String key, String name) async => false;
Future<bool> soruVideoRemove(String key) async => false;
