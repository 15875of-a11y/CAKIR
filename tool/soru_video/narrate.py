"""Bir sahne dosyasındaki STEPS metinlerini EMA Lightning ile seslendirir: audio/<ad>/<i>.wav + durations.json.
Doğal öğretmen temposu: her cümle ayrı üretilir, aralarına düşünme payı (sessizlik) konur; soru cümlesinden sonra daha uzun."""
import json
import re
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

from ema_tts import EMA, RATE

PAUSE = {".": 0.6, "!": 0.6, "?": 1.0, ":": 0.45}
COMMA = 0.0  # virgülde model zaten nefes alıyor

scene = Path(sys.argv[1])
models = Path(sys.argv[2])
speed = float(sys.argv[3]) if len(sys.argv) > 3 else 0.88
src = scene.read_text()
ns = {"__file__": str(scene)}
exec(compile(src.split("def dur(")[0].replace("from manim import *", ""), str(scene), "exec"), ns)
out = scene.parent / "audio" / scene.stem
out.mkdir(parents=True, exist_ok=True)
tts = EMA(models)
durs = []
for i, text in enumerate(ns["STEPS"]):
    parts = [p for p in re.split(r"(?<=[.!?:])\s+", text.strip()) if p]
    chunks = []
    for p in parts:
        chunks.append(tts.say(p, speed=speed, seed=7))
        chunks.append(np.zeros(int(PAUSE.get(p[-1], 0.5) * RATE), np.float32))
    a = np.concatenate(chunks)
    sf.write(out / f"{i}.wav", a, RATE)
    durs.append(round(len(a) / RATE, 3))
(out / "durations.json").write_text(json.dumps(durs))
print("adım süreleri:", durs, "toplam", round(sum(durs), 1), "sn")
