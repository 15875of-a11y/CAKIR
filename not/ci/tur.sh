#!/bin/bash
# Bu turda denenecekler. Atölye derlemeden sonra çağırır; ekran görüntüleri $CIKTI klasörüne konur.
set -uo pipefail
kimlik=com.cakir.not
cek() { sleep "${2:-2}"; xcrun simctl io "$SIMULATOR_UDID" screenshot --type=jpeg "$CIKTI/$1.jpg" > /dev/null 2>&1; }
dene() { TEST_RUNNER_TUR_CIKTI="$CIKTI" xcodebuild test-without-building -xctestrun "$XCTESTRUN" -destination "id=$SIMULATOR_UDID" "$@" 2>&1 \
  | grep -E "^Test Case .*(passed|failed)|error:|Executed|TEST " | tail -60; }
xcrun simctl install "$SIMULATOR_UDID" "$APP"
xcrun simctl status_bar "$SIMULATOR_UDID" override --time 09:41 --batteryState charged --batteryLevel 100 > /dev/null 2>&1
xcrun simctl launch --terminate-running-process "$SIMULATOR_UDID" $kimlik -storageRoot tur -resetStorage -seedLibrary 4 -seedHandwriting -AppleLanguages "(tr)" -AppleLocale tr_TR
cek kitaplik 9
xcrun simctl terminate "$SIMULATOR_UDID" $kimlik
dene -only-testing:OwlLunaUITests/StickerUITests
