#!/bin/bash
# Bu turda denenecekler. Atölye derlemeden sonra çağırır; ekran görüntüleri $CIKTI klasörüne konur.
set -uo pipefail
kimlik=com.cakir.not
cek() { sleep "${2:-2}"; xcrun simctl io "$SIMULATOR_UDID" screenshot --type=jpeg "$CIKTI/$1.jpg" > /dev/null 2>&1; }
dene() { TEST_RUNNER_TUR_CIKTI="$CIKTI" xcodebuild test-without-building -test-timeouts-enabled YES -maximum-test-execution-time-allowance 300 -xctestrun "$XCTESTRUN" -destination "id=$SIMULATOR_UDID" -parallel-testing-enabled NO "$@" 2>&1 \
  | grep -E "^Test Case .*(passed|failed)|error:|Executed|TEST |✘|✔ (Suite|Test run)" | tail -120; }
ac() { xcrun simctl launch --terminate-running-process "$SIMULATOR_UDID" $kimlik -AppleLanguages "(tr)" -AppleLocale tr_TR "$@" > /dev/null; }
xcrun simctl install "$SIMULATOR_UDID" "$APP"
xcrun simctl status_bar "$SIMULATOR_UDID" override --time 09:41 --batteryState charged --batteryLevel 100 > /dev/null 2>&1
ac -storageRoot tur -resetStorage -seedLibrary 4 -seedHandwriting
cek kitaplik 9
ac -storageRoot bos -resetStorage; cek ilk-acilis 7
for an in 700 1600 1850; do ac -splashFreeze $an; cek "acilis-$an" 4; done
xcrun simctl ui "$SIMULATOR_UDID" appearance dark
ac -splashFreeze 1600; cek acilis-koyu 4
ac -storageRoot tur; cek kitaplik-koyu 6
xcrun simctl ui "$SIMULATOR_UDID" appearance light
xcrun simctl terminate "$SIMULATOR_UDID" $kimlik
dene -only-testing:OwlLunaTests/ShowcaseTests
dene -only-testing:OwlLunaUITests/ShowcaseUITests
dene -only-testing:OwlLunaTests/ReadyItemTests -only-testing:OwlLunaTests/ReadyPaperTests -only-testing:OwlLunaTests/AppearanceTests -only-testing:OwlLunaTests/ShapeSnapTests -only-testing:OwlLunaTests/PenDrawingTests
dene -only-testing:OwlLunaUITests/PenTrayUITests
# 13 inçlik iPad'de de çekilir. Bellek iki simülatöre yetmediği için önce ilki kapanır.
buyuk=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
for runtime in sorted((r for r in devices if "iOS-" in r), key=lambda r: [int(x) for x in r.rsplit("iOS-", 1)[1].split("-")], reverse=True):
    for device in devices[runtime]:
        if device["name"].startswith("iPad Pro 13"):
            print(device["udid"]); sys.exit()
')
if [ -n "$buyuk" ]; then
  xcrun simctl shutdown "$SIMULATOR_UDID"
  xcrun simctl bootstatus "$buyuk" -b > /dev/null
  xcrun simctl status_bar "$buyuk" override --time 09:41 --batteryState charged --batteryLevel 100 > /dev/null 2>&1
  mkdir -p "$CIKTI/13"
  ( SIMULATOR_UDID="$buyuk"; CIKTI="$CIKTI/13"
    dene -only-testing:OwlLunaTests/ShowcaseTests
    dene -only-testing:OwlLunaUITests/ShowcaseUITests -only-testing:OwlLunaUITests/LocalizationUITests )
  xcrun simctl shutdown "$buyuk"
  xcrun simctl boot "$SIMULATOR_UDID"
else
  echo "13 inçlik iPad yok"
fi
