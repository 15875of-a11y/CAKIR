/// Web dışında konuşma tanıma yok; klavyedeki dikte kullanılır.
bool speechSupported() => false;
bool speechStart(void Function(String text) onText, void Function(String error) onEnd) => false;
void speechStop() {}
