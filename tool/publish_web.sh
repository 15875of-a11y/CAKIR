#!/usr/bin/env bash
# ÇAKIR web sürümünü derleyip docs/cakir'e koyar.
# Dosyalara sürüm damgası (?v=...) eklenir; böylece telefon/tarayıcı
# GitHub Pages önbelleğindeki eski sürümü değil yenisini yükler.
set -euo pipefail
cd "$(dirname "$0")/.."
# Bulut (Supabase) bilgileri: supabase/public.env (SUPABASE_URL=..., SUPABASE_ANON_KEY=...)
defines=()
if [ -f supabase/public.env ]; then
  set -a; . supabase/public.env; set +a
fi
[ -n "${SUPABASE_URL:-}" ] && defines+=(--dart-define=SUPABASE_URL="$SUPABASE_URL" --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-}")
flutter build web --release --no-web-resources-cdn --base-href /CAKIR/cakir/ "${defines[@]}"
rm -rf docs/cakir
cp -r build/web docs/cakir
# PDF işaretleme bölümü kendi adresinde durur (/CAKIR/pdf/): ayrı uygulama olarak da kurulabilsin diye
# ÇAKIR'ın klasörünün dışında. ÇAKIR onu ../pdf/ adresinden açar.
rm -rf docs/pdf
mv docs/cakir/pdf docs/pdf
cd docs/cakir
rm -rf canvaskit/webparagraph canvaskit/skwasm* canvaskit/wimp* flutter.js.map .last_build_id
find . -name '*.symbols' -delete
v=$(sha1sum main.dart.js | cut -c1-10)
sed -i "s#\"main.dart.js\"#\"main.dart.js?v=$v\"#g" flutter_bootstrap.js
sed -i "s#src=\"flutter_bootstrap.js\"#src=\"flutter_bootstrap.js?v=$v\"#" index.html
sed -i "s#__BUILD__#$v#" index.html
printf '%s' "$v" > ver.txt
grep -q "main.dart.js?v=$v" flutter_bootstrap.js
grep -q "flutter_bootstrap.js?v=$v" index.html
test -f ../pdf/index.html
echo "docs/cakir ve docs/pdf hazır (sürüm $v)"
