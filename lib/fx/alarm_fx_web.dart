import 'dart:js_interop';

@JS('cakirAlarm')
external _Alarm? get _alarm;

extension type _Alarm(JSObject _) implements JSObject {
  external void start(bool torch);
  external void stop();
  external void notify(String title, String body);
  external void askNotify();
}

void alarmStart({bool torch = true}) {
  try {
    _alarm?.start(torch);
  } catch (_) {}
}

void alarmStop() {
  try {
    _alarm?.stop();
  } catch (_) {}
}

void alarmNotify(String title, String body) {
  try {
    _alarm?.notify(title, body);
  } catch (_) {}
}

void alarmAskNotify() {
  try {
    _alarm?.askNotify();
  } catch (_) {}
}

/// Kısayollar'ın açtığı adresteki ?ekran=alarm|kilit
String? startScreen() => Uri.base.queryParameters['ekran'];
