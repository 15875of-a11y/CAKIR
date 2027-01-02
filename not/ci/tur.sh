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
ac -storageRoot bos -resetStorage; cek ilk-acilis 8
xcrun simctl terminate "$SIMULATOR_UDID" $kimlik
# Parmakla basılı tutunca PencilKit'in kendi baloncuğu da açılıyordu: yalnız bizim kart kalmalı.
dene -only-testing:OwlLunaUITests/HoldInkUITests
dene -only-testing:OwlLunaTests/ShowcaseTests -only-testing:OwlLunaTests/LoneFingerHoldTests
dene -only-testing:OwlLunaUITests/ShowcaseUITests/testHeldWritingOnItsSide
# Tasarıma uydurulan testler ve sağ tık.
dene -only-testing:OwlLunaUITests/HeldMenuUITests -only-testing:OwlLunaUITests/TextSizeUITests -only-testing:OwlLunaUITests/PointerHighlightUITests \
  -only-testing:OwlLunaUITests/EditorModesUITests/testAStickerOfYourOwnIsMadeFromAPhoto
