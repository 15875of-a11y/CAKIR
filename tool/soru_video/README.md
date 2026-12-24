# Soru çözüm videosu (ücretsiz, çevrimdışı Türkçe ses)

Seslendirme: EMA Lightning (Apache 2.0, ~35 MB, internetsiz ve GPU'suz çalışır), ONNX sürümü.
Animasyon: Manim. Birleştirme: FFmpeg (Manim kendisi çağırır).
Ücretli API yok.

## Kurulum (bir kez)
- Sistem: ffmpeg, LaTeX (texlive-latex-extra, dvisvgm), libcairo2-dev, libpango1.0-dev
- `pip install -r requirements.txt`

## Video üret
`bash yap.sh soru1.py Soru1`

## Yeni soru eklemek
`soru1.py`yi kopyala, değiştir:
- `STEPS`: her adımda söylenecek cümle. Harfleri okunduğu gibi yaz (a be, be ce), formülleri sözle.
- `construct()`: her adım için `self.step(i, animasyonlar...)`. Animasyon süresi o adımın sesine göre ayarlanır.

## Ses kontrolü
`python check_asr.py audio/soru1/1.wav`: sesi Whisper ile yazıya geri çevirir, anlaşılır mı bakarsın.
