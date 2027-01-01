import 'dart:typed_data';

/// Cihaza dosya kaydetme yalnız web'de var.
bool filesSupported() => false;
Future<bool> filePut(String key, Uint8List bytes, String name) async => false;
Future<bool> fileRemove(String key) async => false;
Future<bool> fileOpen(String key) async => false;
Future<bool> fileDownload(Uint8List bytes, String name) async => false;
Future<String> fileGive(Uint8List bytes, String name) async => 'no';
bool filesTouch() => false;
bool fileShow(Uint8List bytes, String name) => false;

/// Testler için: PDF bölümünü açma isteklerini görür.
bool Function({Uint8List? bytes, String? name, String? key})? pdfMarkHook;
bool pdfMark({Uint8List? bytes, String? name, String? key}) => pdfMarkHook?.call(bytes: bytes, name: name, key: key) ?? false;
