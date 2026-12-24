"""Bir sahne dosyasındaki STEPS metinlerini EMA Lightning ile seslendirir: audio/<ad>/<i>.wav + durations.json."""
import importlib.util, json, sys
from pathlib import Path
import soundfile as sf
from ema_tts import EMA, RATE

scene = Path(sys.argv[1]); models = Path(sys.argv[2]); speed = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
spec = importlib.util.spec_from_file_location("s", scene)
# Manim'i yüklemeden yalnız STEPS'i okumak için dosyayı metin olarak çalıştır
src = scene.read_text()
ns = {"__file__": str(scene)}
exec(compile(src.split("def dur(")[0].replace("from manim import *", ""), str(scene), "exec"), ns)
out = scene.parent / "audio" / scene.stem
out.mkdir(parents=True, exist_ok=True)
tts = EMA(models)
durs = []
for i, text in enumerate(ns["STEPS"]):
    a = tts.say(text, speed=speed, seed=7)
    sf.write(out / f"{i}.wav", a, RATE)
    durs.append(round(len(a) / RATE, 3))
(out / "durations.json").write_text(json.dumps(durs))
print("adım süreleri:", durs, "toplam", round(sum(durs), 1), "sn")
