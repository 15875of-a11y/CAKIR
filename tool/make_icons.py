#!/usr/bin/env python3
"""ÇAKIR uygulama ikonlarını üretir (web, Android, iOS).

Kullanım:  python3 tool/make_icons.py   (Pillow gerekir)
"""
import glob
import pathlib

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = ROOT / "assets" / "fonts" / "Jakarta-800.ttf"
GOLD = (255, 181, 71)
BG_TOP = (30, 38, 66)
BG_BOTTOM = (9, 13, 22)


def master(size: int, scale: float = 1.0) -> Image.Image:
    s = size * 4
    img = Image.new("RGB", (s, s), BG_BOTTOM)
    d = ImageDraw.Draw(img)
    for y in range(s):  # dikey degrade
        t = y / (s - 1)
        c = tuple(int(BG_TOP[i] * (1 - t) + BG_BOTTOM[i] * t) for i in range(3))
        d.line([(0, y), (s, y)], fill=c)

    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    r = int(s * 0.42)
    cx, cy = int(s * 0.78), int(s * 0.18)
    gd.ellipse([cx - r, cy - r, cx + r, cy + r], fill=GOLD + (45,))
    glow = glow.filter(ImageFilter.GaussianBlur(s * 0.12))
    img = Image.alpha_composite(img.convert("RGBA"), glow)

    d = ImageDraw.Draw(img)
    font = ImageFont.truetype(str(FONT), int(s * 0.66 * scale))
    text = "Ç"
    bbox = d.textbbox((0, 0), text, font=font)
    w, h = bbox[2] - bbox[0], bbox[3] - bbox[1]
    x = (s - w) / 2 - bbox[0]
    y = (s - h) / 2 - bbox[1]
    d.text((x, y), text, font=font, fill=GOLD)

    return img.convert("RGB").resize((size, size), Image.LANCZOS)


def save(path: pathlib.Path, size: int, scale: float = 1.0) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    master(size, scale).save(path)


def main() -> None:
    web = ROOT / "web"
    save(web / "icons" / "Icon-192.png", 192)
    save(web / "icons" / "Icon-512.png", 512)
    save(web / "icons" / "Icon-maskable-192.png", 192, 0.78)
    save(web / "icons" / "Icon-maskable-512.png", 512, 0.78)
    save(web / "icons" / "apple-touch-icon.png", 180)
    save(web / "favicon.png", 64)

    for folder, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        p = ROOT / "android" / "app" / "src" / "main" / "res" / f"mipmap-{folder}" / "ic_launcher.png"
        if p.parent.exists():
            save(p, size)

    for f in glob.glob(str(ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset" / "*.png")):
        size = Image.open(f).size[0]
        save(pathlib.Path(f), size)
    print("ikonlar üretildi")


if __name__ == "__main__":
    main()
