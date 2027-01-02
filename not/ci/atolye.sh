#!/bin/bash
# Atölyenin bir turu: yeni değişikliği bekler, derler, not/ci/tur.sh'i çalıştırır.
set -uo pipefail
TUR=$(( ${TUR:-0} + 1 ))
echo "TUR=$TUR" >> "$GITHUB_ENV"
cikti="$RUNNER_TEMP/cikti"; rm -rf "$cikti"; mkdir -p "$cikti"
cd "$GITHUB_WORKSPACE"
son=$(cat "$RUNNER_TEMP/son" 2>/dev/null || true)
if [ "$TUR" -gt 1 ]; then
  bekle=$(( $(date +%s) + 60 * ${ATOLYE_DAKIKA:-45} ))
  while :; do
    git fetch -q --depth 1 origin main 2>/dev/null
    yeni=$(git rev-parse FETCH_HEAD:not 2>/dev/null || true)
    [ -n "$yeni" ] && [ "$yeni" != "$son" ] && break
    if [ "$(date +%s)" -gt "$bekle" ]; then
      echo "Yeni değişiklik yok, atölye kapanıyor."; echo "BITTI=1" >> "$GITHUB_ENV"; exit 0
    fi
    sleep 8
  done
  git reset -q --hard FETCH_HEAD
fi
git rev-parse HEAD:not > "$RUNNER_TEMP/son"
{ echo "tur $TUR"; git log -1 --format='%h %s'; date -u; } | tee "$cikti/tur.txt"
cd not
basla=$(date +%s)
xcodebuild build-for-testing \
  -project OwlLuna.xcodeproj -scheme OwlLuna \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$RUNNER_TEMP/DD" \
  -IDEBuildingContinueBuildingAfterErrors=YES \
  ARCHS="$(uname -m)" COMPILER_INDEX_STORE_ENABLE=NO \
  > "$RUNNER_TEMP/derleme.log" 2>&1
durum=$?
echo "derleme: $durum, $(( $(date +%s) - basla )) sn" | tee -a "$cikti/tur.txt"
grep -E '(error|warning): ' "$RUNNER_TEMP/derleme.log" | sed "s#$GITHUB_WORKSPACE/##" | sort -u | head -200 > "$cikti/derleme-hatalari.txt"
if [ $durum -ne 0 ]; then
  gzip -c "$RUNNER_TEMP/derleme.log" > "$cikti/derleme.log.gz"; cat "$cikti/derleme-hatalari.txt"; exit 0
fi
export XCTESTRUN=$(ls "$RUNNER_TEMP"/DD/Build/Products/*.xctestrun | head -1)
export APP="$RUNNER_TEMP/DD/Build/Products/Debug-iphonesimulator/OwlLuna.app" CIKTI="$cikti"
python3 ci/simctl.py bootstatus "$SIMULATOR_UDID" > /dev/null
basla=$(date +%s)
# Takılan bir deneme atölyeyi kilitlemesin: 30 dakikada biter.
perl -e 'alarm shift @ARGV; exec @ARGV' 1800 bash ci/tur.sh > "$cikti/deneme.txt" 2>&1
echo "deneme: $?, $(( $(date +%s) - basla )) sn" | tee -a "$cikti/tur.txt"
pkill -f "xcodebuild test-without-building" && sleep 2
tail -40 "$cikti/deneme.txt"
exit 0
