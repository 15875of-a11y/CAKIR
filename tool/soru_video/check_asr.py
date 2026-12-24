import subprocess, sys
import numpy as np, soundfile as sf
from faster_whisper import WhisperModel
m = WhisperModel("small", device="cpu", compute_type="int8")
for f in sys.argv[1:]:
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f, "-ar", "16000", "-ac", "1", "_16k.wav"], check=True)
    a, _ = sf.read("_16k.wav", dtype="float32")
    seg, _ = m.transcribe(a, language="tr")
    print(f, "=>", " ".join(s.text.strip() for s in seg))
