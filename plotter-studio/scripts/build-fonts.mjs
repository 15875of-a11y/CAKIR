// Converts Hershey/EMS SVG single-stroke fonts (MIT/OFL, from the `hersheytext` package)
// into a compact JSON: polylines in font units, y-up, baseline 0.
import fs from 'node:fs';
import path from 'node:path';
const src = process.argv[2];
const out = process.argv[3];
const index = JSON.parse(fs.readFileSync(path.join(src, 'index.json'), 'utf8'));
const decode = (s) => s.replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16)))
  .replace(/&amp;/g, '&').replace(/&apos;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>');
const fonts = [];
for (const [id, meta] of Object.entries(index)) {
  const svg = fs.readFileSync(path.join(src, meta.file), 'utf8');
  const defAdv = +(/<font[^>]*horiz-adv-x="([\d.]+)"/.exec(svg)?.[1] ?? 500);
  const lic = /License:\s*(.*)/.exec(svg)?.[1]?.trim() ?? '';
  const glyphs = {};
  for (const m of svg.matchAll(/<glyph\s([^>]*?)\/?>/g)) {
    const attrs = m[1];
    const u = /unicode="([^"]*)"/.exec(attrs);
    if (!u) continue;
    const ch = decode(u[1]);
    if ([...ch].length !== 1) continue;
    const adv = +(/horiz-adv-x="([\d.\-]+)"/.exec(attrs)?.[1] ?? defAdv);
    const d = /\sd="([^"]*)"/.exec(' ' + attrs)?.[1] ?? '';
    const strokes = [];
    let cur = null;
    const toks = d.match(/[A-Za-z]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?/g) ?? [];
    for (let i = 0; i < toks.length; ) {
      const t = toks[i];
      if (t === 'M' || t === 'L') {
        const x = Math.round(+toks[i + 1]), y = Math.round(+toks[i + 2]);
        if (t === 'M' || !cur) { cur = [x, y]; strokes.push(cur); } else cur.push(x, y);
        i += 3;
      } else if (t === 'C') {
        const [x0, y0] = cur ? cur.slice(-2) : [0, 0];
        const n = toks.slice(i + 1, i + 7).map(Number);
        if (!cur) { cur = [x0, y0]; strokes.push(cur); }
        for (let k = 1; k <= 8; k++) {
          const tt = k / 8, u = 1 - tt;
          const x = u*u*u*x0 + 3*u*u*tt*n[0] + 3*u*tt*tt*n[2] + tt*tt*tt*n[4];
          const y = u*u*u*y0 + 3*u*u*tt*n[1] + 3*u*tt*tt*n[3] + tt*tt*tt*n[5];
          cur.push(Math.round(x), Math.round(y));
        }
        i += 7;
      } else if (t === 'Z' || t === 'z') {
        if (cur && cur.length >= 4) cur.push(cur[0], cur[1]);
        i++;
      } else if (/^[-\d.]/.test(t)) {
        // implicit lineto
        const x = Math.round(+toks[i]), y = Math.round(+toks[i + 1]);
        if (!cur) { cur = [x, y]; strokes.push(cur); } else cur.push(x, y);
        i += 2;
      } else i++;
    }
    glyphs[ch] = [Math.round(adv), strokes.filter((s) => s.length >= 4)];
  }
  fonts.push({ id, name: meta.name, license: lic, glyphs });
}
fs.writeFileSync(out, JSON.stringify(fonts));
console.log('fonts', fonts.length, 'bytes', fs.statSync(out).size);
