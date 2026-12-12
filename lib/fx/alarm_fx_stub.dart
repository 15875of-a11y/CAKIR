/// Web dışı platformlarda alarm efektleri yok (titreşim için HapticFeedback kullanılır).
void alarmStart({bool torch = true}) {}
void alarmStop() {}
void alarmNotify(String title, String body) {}
void alarmAskNotify() {}
String? startScreen() => null;
