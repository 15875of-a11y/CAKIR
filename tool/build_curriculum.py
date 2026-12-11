#!/usr/bin/env python3
"""data/curriculum.txt -> assets/curriculum.json

Kullanım:  python3 tool/build_curriculum.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "curriculum.txt"
OUT = ROOT / "assets" / "curriculum.json"


def slug(s: str) -> str:
    tr = str.maketrans("çğıöşüÇĞİÖŞÜ", "cgiosuCGIOSU")
    return re.sub(r"[^a-z0-9]+", "-", s.translate(tr).lower()).strip("-")


def main() -> None:
    exams = []
    exam = subject = unit = None
    unit_counter = {}

    for raw in SRC.read_text(encoding="utf-8").splitlines():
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
            unit_counter = {}
        elif line.startswith("##"):
            grade, name = [p.strip() for p in line[2:].split("|", 1)]
            grade = int(grade)
            unit_counter[grade] = unit_counter.get(grade, 0) + 1
            unit = {"grade": grade, "no": unit_counter[grade], "name": name, "topics": []}
            subject["units"].append(unit)
        elif line.startswith("-"):
            parts = [p.strip() for p in line[1:].split("|")]
            n = len(unit["topics"]) + 1
            prefix = str(unit["grade"]) if unit["grade"] else subject["short"][:1]
            code = f"{prefix}.{unit['no']}.{n}"
            topic = {"id": f"{subject['id']}-{slug(code)}", "code": code, "name": parts[0]}
            if len(parts) > 1 and parts[1]:
                topic["minutes"] = int(parts[1])
            if len(parts) > 2 and parts[2]:
                topic["questions"] = int(parts[2])
            unit["topics"].append(topic)

    data = {"version": 1, "title": "Maarif Modeli (taslak)", "exams": exams}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
    total = sum(len(u["topics"]) for e in exams for s in e["subjects"] for u in s["units"])
    print(f"{OUT.relative_to(ROOT)}: {len(exams)} sınav, {total} konu")


if __name__ == "__main__":
    main()
