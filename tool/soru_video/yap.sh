#!/usr/bin/env bash
# Kullanım: bash yap.sh soru1.py Soru1 [hız]
# 1) EMA Lightning modelini indirir (bir kez, ~35 MB)  2) adımları seslendirir  3) Manim ile MP4 çıkarır
set -e
cd "$(dirname "$0")"
SCENE=${1:-soru1.py}; CLS=${2:-Soru1}; SPEED=${3:-0.88}
mkdir -p models
for f in text.onnx sound.onnx decoder.onnx meta.json; do
  [ -s models/$f ] || curl -sL -o models/$f "https://huggingface.co/ozcancelik/ema-lightning-onnx/resolve/main/$f"
done
python narrate.py "$SCENE" models "$SPEED"
manim -qh --disable_caching "$SCENE" "$CLS"
echo "Hazır: media/videos/${SCENE%.py}/1080p60/$CLS.mp4"
