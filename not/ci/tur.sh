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
# Büyük harfle yazılan başlık da tek kelime; düğme renkleri okunur kalmalı.
dene -only-testing:OwlLunaTests/InkWordTests -only-testing:OwlLunaTests/DesignTokenTests -only-testing:OwlLunaTests/HoldInkTests
dene -only-testing:OwlLunaUITests/HoldInkUITests/testAFingerHeldWhereOnlyThePencilWritesOpensOneCard
# Fotoğraf seçicinin onay düğmesi.
dene -only-testing:OwlLunaUITests/EditorModesUITests/testAStickerOfYourOwnIsMadeFromAPhoto -only-testing:OwlLunaUITests/HeldMenuUITests/testHoldingYourOwnStickerOpensItsMenuWithoutPlacingIt
# Yazı boyuna uyan kalem kutusu ve etiket çekmecesi; denetlenen ekranlar.
dene -only-testing:OwlLunaUITests/EditorModesUITests/testCaughtInkIsResizedStretchedAndTurnedByItsHandles -only-testing:OwlLunaUITests/ShapePointsUITests
dene -only-testing:OwlLunaUITests/ToolTrayUITests
