#!/usr/bin/env python3
"""data/curriculum.txt (+ data/aliases.txt) -> assets/curriculum.json

Kullanım:  python3 tool/build_curriculum.py

Konu kimlikleri konu adından üretilir (sıra değişse de aynı kalır):
  <ders>-<sınıf>-<ad-slug>
Eski kimlikler data/aliases.txt içinde "eski = yeni" olarak tutulur; uygulama
açılırken kayıtlı ilerlemeyi yeni kimliğe taşır.
"""
import json
import pathlib
import re
import sys
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "curriculum.txt"
ALIASES = ROOT / "data" / "aliases.txt"
OUT = ROOT / "assets" / "curriculum.json"


def slug(s: str) -> str:
    tr = str.maketrans("çğıöşüâîûÇĞİÖŞÜÂÎÛ", "cgiosuaiuCGIOSUAIU")
    return re.sub(r"[^a-z0-9]+", "-", s.translate(tr).lower()).strip("-")


def topic_id(subject: str, grade: int, name: str, used: set) -> str:
    base = f"{subject}-{grade}-{slug(name)[:40].rstrip('-')}"
    tid, n = base, 2
    while tid in used:
        tid, n = f"{base}-{n}", n + 1
    used.add(tid)
    return tid


def main() -> None:
    exams = []
    exam = subject = unit = topic = None
    used: set = set()
    errors = []

    text = unicodedata.normalize("NFC", SRC.read_text(encoding="utf-8"))
    for no, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or (line.startswith("#") and not line.startswith(("#subject", "##"))):
            continue
        if line.startswith("@exam"):
            eid, name, stage = [p.strip() for p in line[5:].split("|")]
            exam = {"id": eid, "name": name, "stage": stage, "subjects": []}
            exams.append(exam)
        elif line.startswith("#subject"):
            parts = [p.strip() for p in line[8:].split("|")]
            sid, name, short, color, mins, qs = parts[:6]
            fields = [f.strip() for f in parts[6].split(",")] if len(parts) > 6 else []
            subject = {
                "id": sid, "name": name, "short": short, "color": color,
                "minutes": int(mins), "questions": int(qs), "fields": fields, "units": [],
            }
            exam["subjects"].append(subject)
            unit = topic = None
        elif line.startswith("##"):
            parts = [p.strip() for p in line[2:].split("|")]
            grade = int(parts[0])
            n = sum(1 for u in subject["units"] if u["grade"] == grade) + 1
            unit = {"grade": grade, "no": n, "name": parts[1], "topics": []}
            if len(parts) > 2 and parts[2]:
                unit["hours"] = int(parts[2])
            subject["units"].append(unit)
            topic = None
        elif line.startswith("-"):
            parts = [p.strip() for p in line[1:].split("|")]
            n = len(unit["topics"]) + 1
            prefix = str(unit["grade"]) if unit["grade"] else subject["short"][:1]
            topic = {
                "id": topic_id(subject["id"], unit["grade"], parts[0], used),
                "code": f"{prefix}.{unit['no']}.{n}",
                "name": parts[0],
            }
            if len(parts) > 1 and parts[1]:
                topic["minutes"] = int(parts[1])
            if len(parts) > 2 and parts[2]:
                topic["questions"] = int(parts[2])
            unit["topics"].append(topic)
        elif line.startswith(">"):
            code, _, text = line[1:].partition("|")
            if not text:
                errors.append(f"{no}: kazanım '<kod> | <metin>' olmalı")
                continue
            owner = topic if topic is not None else unit
            owner.setdefault("outcomes", []).append([code.strip(), text.strip()])
        else:
            errors.append(f"{no}: anlaşılamadı: {line}")

    ids = {t["id"] for e in exams for s in e["subjects"] for u in s["units"] for t in u["topics"]}
    aliases = {}
    if ALIASES.exists():
        for no, raw in enumerate(ALIASES.read_text(encoding="utf-8").splitlines(), 1):
            line = raw.split("#", 1)[0].strip()
            if not line:
                continue
            old, _, new = (p.strip() for p in line.partition("="))
            if new not in ids:
                errors.append(f"aliases.txt:{no}: bilinmeyen konu {new}")
            aliases[old] = new

    if errors:
        print("\n".join(errors), file=sys.stderr)
        sys.exit(1)

    data = {"version": 2, "title": "Türkiye Yüzyılı Maarif Modeli", "exams": exams, "aliases": aliases}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    units = [u for e in exams for s in e["subjects"] for u in s["units"]]
    outs = sum(len(u.get("outcomes", [])) + sum(len(t.get("outcomes", [])) for t in u["topics"]) for u in units)
    print(f"{OUT.relative_to(ROOT)}: {len(exams)} sınav, {len(ids)} konu, {outs} kazanım, {len(aliases)} eski kimlik")


if __name__ == "__main__":
    main()
