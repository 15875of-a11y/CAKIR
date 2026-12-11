// Copies the single-file build into ../docs (GitHub Pages) and creates a gzip copy for the FluidNC flash.
import fs from 'node:fs';
import zlib from 'node:zlib';
const out = new URL('../../docs/', import.meta.url);
fs.mkdirSync(out, { recursive: true });
for (const f of fs.readdirSync(new URL('../dist/', import.meta.url))) fs.copyFileSync(new URL('../dist/' + f, import.meta.url), new URL(f, out));
const html = fs.readFileSync(new URL('../dist/index.html', import.meta.url));
fs.writeFileSync(new URL('plotter.html', out), html);
fs.writeFileSync(new URL('plotter.html.gz', out), zlib.gzipSync(html, { level: 9 }));
fs.writeFileSync(new URL('.nojekyll', out), '');
console.log('docs/ updated:', fs.readdirSync(out).join(', '));
