import 'dart:js_interop';
import 'dart:typed_data';

@JS('cakirFiles')
external _Files? get _files;

extension type _Files(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> put(JSString key, JSUint8Array bytes, JSString name, JSString type);
  external JSPromise<JSBoolean> remove(JSString key);
  external JSPromise<JSBoolean> open(JSString key);
  external JSPromise<JSBoolean> download(JSUint8Array bytes, JSString name, JSString type);
  external JSPromise<JSString> give(JSUint8Array bytes, JSString name, JSString type);
  external JSBoolean show(JSUint8Array bytes, JSString name, JSString type);
  external JSBoolean touch();
}

@JS('cakirPdf')
external _Pdf? get _pdf;

extension type _Pdf(JSObject _) implements JSObject {
  external JSBoolean open(JSUint8Array? bytes, JSString? name, JSString? key);
}

bool filesSupported() => _files != null;

/// PDF işaretleme bölümünü (web/pdf) tam ekran açar.
bool pdfMark({Uint8List? bytes, String? name, String? key}) {
  try {
    return _pdf!.open(bytes?.toJS, name?.toJS, key?.toJS).toDart;
  } catch (_) {
    return false;
  }
}

String _typeOf(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.heic')) return 'image/heic';
  if (n.endsWith('.json')) return 'application/json';
  if (n.endsWith('.csv')) return 'text/csv';
  return 'application/pdf';
}

/// Dosyayı bu cihazın tarayıcısına kaydeder.
Future<bool> filePut(String key, Uint8List bytes, String name) async {
  try {
    return (await _files!.put(key.toJS, bytes.toJS, name.toJS, _typeOf(name).toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> fileRemove(String key) async {
  try {
    return (await _files!.remove(key.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

/// Dosyayı paylaşır (iPhone'da "Dosyalara Kaydet") ya da indirir.
Future<bool> fileDownload(Uint8List bytes, String name) async {
  try {
    return (await _files!.download(bytes.toJS, name.toJS, _typeOf(name).toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

/// [fileDownload] gibi, ama sonucu ayırır: 'ok', 'cancel' (paylaşım menüsü kapatıldı),
/// 'tap' (tarayıcı paylaşım için yeni bir dokunuş istiyor) ya da 'no'.
Future<String> fileGive(Uint8List bytes, String name) async {
  try {
    return (await _files!.give(bytes.toJS, name.toJS, _typeOf(name).toJS).toDart).toDart;
  } catch (_) {
    return 'no';
  }
}

/// Telefon ve tablet mi? (Dosya orada paylaşım menüsüyle kaydedilir.)
bool filesTouch() {
  try {
    return _files!.touch().toDart;
  } catch (_) {
    return false;
  }
}

/// Hazır dosyayı kaydetmeden yeni sekmede gösterir.
bool fileShow(Uint8List bytes, String name) {
  try {
    return _files!.show(bytes.toJS, name.toJS, _typeOf(name).toJS).toDart;
  } catch (_) {
    return false;
  }
}

/// Kayıtlı dosyayı yeni sekmede açar.
Future<bool> fileOpen(String key) async {
  try {
    return (await _files!.open(key.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}
