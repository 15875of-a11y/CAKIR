import 'dart:typed_data';

/// Cihaza dosya kaydetme yalnız web'de var.
bool filesSupported() => false;
Future<bool> filePut(String key, Uint8List bytes, String name) async => false;
Future<bool> fileRemove(String key) async => false;
Future<bool> fileOpen(String key) async => false;
Future<bool> fileDownload(Uint8List bytes, String name) async => false;
