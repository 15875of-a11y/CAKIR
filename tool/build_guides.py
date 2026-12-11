#!/usr/bin/env python3
"""data/guides/*.txt dosyalarından assets/guides.json üretir.

Biçim (her konu bir blok):
  = konu-id
  ozet: ...
  on: ...      (ön bilgi, tekrar edebilir)
  dinle: ...   (derste dikkat et)
  sor: ...     (hocaya sorulacak soru)
  madde: ...   (kontrol listesi / kazanım)
  tuzak: ...   (sık hata)
"""
import glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LISTS = {'on', 'dinle', 'sor', 'madde', 'tuzak'}

def main():
    cur = json.load(open(os.path.join(ROOT, 'assets', 'curriculum.json'), encoding='utf-8'))
    ids = {t['id'] for e in cur['exams'] for s in e['subjects'] for u in s['units'] for t in u['topics']}
    out, cur_id, errors = {}, None, []
    for path in sorted(glob.glob(os.path.join(ROOT, 'data', 'guides', '*.txt'))):
        for n, raw in enumerate(open(path, encoding='utf-8'), 1):
            line = raw.strip()
            if not line or line.startswith('#'):
                continue
            where = f'{os.path.basename(path)}:{n}'
            if line.startswith('='):
                cur_id = line[1:].strip()
                if cur_id not in ids:
                    errors.append(f'{where}: bilinmeyen konu {cur_id}')
                if cur_id in out:
                    errors.append(f'{where}: tekrar eden konu {cur_id}')
                out[cur_id] = {}
                continue
            if cur_id is None or ':' not in line:
                errors.append(f'{where}: anlaşılamadı: {line}')
                continue
            key, val = (x.strip() for x in line.split(':', 1))
            if key == 'ozet':
                out[cur_id]['ozet'] = val
            elif key in LISTS:
                out[cur_id].setdefault(key, []).append(val)
            else:
                errors.append(f'{where}: bilinmeyen alan {key}')
    if errors:
        print('\n'.join(errors), file=sys.stderr)
        sys.exit(1)
    dst = os.path.join(ROOT, 'assets', 'guides.json')
    json.dump({'version': 1, 'topics': out}, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print(f'{len(out)} konu rehberi -> assets/guides.json')

if __name__ == '__main__':
    main()
