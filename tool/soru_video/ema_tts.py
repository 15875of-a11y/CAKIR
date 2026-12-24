"""EMA Lightning (ONNX) ile çevrimdışı Türkçe seslendirme: metin -> 48 kHz WAV. PyTorch gerekmez.
web/tts.js'teki ön işleme, parçalama, plan ve pencereli kod çözmenin Python karşılığı."""
import json
import re
import sys
import unicodedata
from pathlib import Path

import numpy as np
import onnxruntime as ort
import soundfile as sf
from normalizer_tr import Normalizer

RATE, FIRST_WINDOW, WINDOW, CONTEXT = 48000, 25, 100, 8
TURKISH = set("çğıöşüÇĞİÖŞÜ")
TYPO = {"’": "'", "‘": "'", "ʼ": "'", "´": "'", "`": "'", "“": '"', "”": '"', "„": '"', "«": '"', "»": '"',
        "–": "-", "—": "-", "−": "-", "…": "..."}


class EMA:
    def __init__(self, models: Path):
        so = ort.SessionOptions()
        so.intra_op_num_threads = 4
        self.text = ort.InferenceSession(str(models / "text.onnx"), so)
        self.sound = ort.InferenceSession(str(models / "sound.onnx"), so)
        self.dec = ort.InferenceSession(str(models / "decoder.onnx"), so)
        meta = json.loads((models / "meta.json").read_text())
        self.meta = meta
        self.stoi = {c: i for i, c in enumerate(meta["vocab"])}
        self.alpha = {v for v in meta["vocab"] if len(v) == 1}
        self.norm = Normalizer()

    def frontend(self, text):
        text = " ".join(self.norm.normalize(b).normalized_text for b in [text])
        text = "".join(TYPO.get(c, c) for c in text).replace("İ", "i").replace("I", "ı").lower()
        out = []
        for ch in text:
            if ch not in TURKISH:
                ch = "".join(c for c in unicodedata.normalize("NFKD", ch) if not unicodedata.combining(c))
            out.append(ch if ch and all(c in self.alpha for c in ch) else " ")
        return re.sub(r"\s+", " ", "".join(out)).strip()

    @staticmethod
    def chunk(text, speed):
        limit = int(min(250, 18 * 10 * speed))
        cuts = [(r"[.!?]+[\"')]*(?= )", 0.25), (r"[,;:](?= )", 0.12), (r"\S(?= )", 0.12)]
        pieces, rest = [], text.strip()
        while rest:
            cut, pause = len(rest), 0.0
            if len(rest) > limit:
                cut, head = limit, rest[: limit + 1]
                for pat, gap in cuts:
                    ends = [m.end() for m in re.finditer(pat, head)]
                    if ends:
                        cut, pause = ends[-1], gap
                        break
            piece, rest = rest[:cut].strip(), rest[cut:].strip()
            if re.search(r"\w", piece):
                if not re.search(r"[.!?]$", piece.rstrip("\"')")):
                    piece = re.sub(r"[,;:\- ]+$", "", piece) + "."
                pieces.append([piece, pause])
        if pieces:
            pieces[-1][1] = 0.0
        return pieces

    @staticmethod
    def plan(cw, wstart, dur, speed):
        dur = dur / speed
        n_words = cw[-1] + 1
        counts = np.zeros(n_words)
        np.add.at(counts, cw, dur)
        counts = np.clip(np.round(counts), 1, 250).astype(np.int64)
        frames = min(int(counts.sum()), 3000)
        fw = np.repeat(np.arange(n_words), counts)[:frames]
        starts = np.cumsum(counts) - counts
        fp = ((np.arange(frames) - starts[fw]) / counts[fw]).astype(np.float32)
        c = np.maximum(dur, 1e-4).astype(np.float32)
        done = np.cumsum(c)
        before = done - c
        total = np.zeros(n_words, np.float32)
        np.add.at(total, cw, c)
        cp = np.clip((done - before[wstart] - 0.5 * c) / np.maximum(total[cw], 1e-8), 0, 1)
        wlen = np.maximum(np.bincount(cw, minlength=n_words).astype(np.float32), 1)
        woff = np.cumsum(wlen) - wlen
        return fw, (woff[cw] + cp * wlen[cw]).astype(np.float32), (woff[fw] + fp * wlen[fw]).astype(np.float32)

    @staticmethod
    def words(text):
        starts = [i for i in range(len(text)) if text[i] != " " and (i == 0 or text[i - 1] == " ")] or [0]
        bounds = [0, *starts[1:], len(text)]
        cw, ws = [], []
        for w in range(len(bounds) - 1):
            for i in range(bounds[w], bounds[w + 1]):
                cw.append(w)
                ws.append(bounds[w])
        return np.array(cw), np.array(ws)

    def say(self, text, speed=1.0, seed=0):
        rng = np.random.default_rng(seed)
        D, hop, steps = self.meta["latent_dim"], self.meta["hop"], len(self.meta["times"])
        out = []
        for k, (piece, pause) in enumerate(self.chunk(self.frontend(text), speed)):
            ids = np.array([[self.stoi.get(c, 1) for c in piece]], np.int64)
            cw, ws = self.words(piece)
            h, dur = self.text.run(None, {"ids": ids})
            fw, cg, fg = self.plan(cw, ws, dur[0], speed)
            T = len(fw)
            noise = rng.standard_normal((1, steps, T, D)).astype(np.float32)
            (lat,) = self.sound.run(None, {"h": h, "cg": cg[None], "fg": fg[None], "cw": cw[None].astype(np.int64),
                                           "fw": fw[None].astype(np.int64), "noise": noise})
            s = 0
            while s < T:
                e = min(T, s + (FIRST_WINDOW if s == 0 else WINDOW))
                a, b = max(0, s - CONTEXT), min(T, e + CONTEXT)
                (audio,) = self.dec.run(None, {"z": np.ascontiguousarray(lat[:, a:b].transpose(0, 2, 1))})
                out.append(audio[0, (s - a) * hop:(e - a) * hop])
                s = e
            if pause:
                out.append(np.zeros(int(pause * RATE), np.float32))
        return np.concatenate(out) if out else np.zeros(1, np.float32)


if __name__ == "__main__":
    models = Path(sys.argv[1])
    tts = EMA(models)
    audio = tts.say(sys.argv[2], speed=float(sys.argv[4]) if len(sys.argv) > 4 else 1.0)
    sf.write(sys.argv[3], audio, RATE)
    print(f"{len(audio) / RATE:.2f} sn")
