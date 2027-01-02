#!/bin/bash
# Bu turda denenecekler. Atölye derlemeden sonra çağırır; ekran görüntüleri $CIKTI klasörüne konur.
set -uo pipefail
kimlik=com.cakir.not
cek() { sleep "${2:-2}"; xcrun simctl io "$SIMULATOR_UDID" screenshot --type=jpeg "$CIKTI/$1.jpg" > /dev/null 2>&1; }
kos() { TEST_RUNNER_TUR_CIKTI="$CIKTI" xcodebuild test-without-building -test-timeouts-enabled YES -maximum-test-execution-time-allowance 300 -xctestrun "$XCTESTRUN" -destination "id=$SIMULATOR_UDID" -parallel-testing-enabled NO "$@" 2>&1; }
dene() { kos "$@" | grep -E "^Test Case .*(passed|failed)|error:|Executed|TEST |✘|✔ (Suite|Test run)" | tail -120; }
# Kalabalık gruplar: yalnız kalanlar ve toplam.
ozet() { kos "$@" | grep -E "^Test Case .*failed|error:|Executed|TEST |exceeded|Restarting" | tail -160; }
ac() { xcrun simctl launch --terminate-running-process "$SIMULATOR_UDID" $kimlik -AppleLanguages "(tr)" -AppleLocale tr_TR "$@" > /dev/null; }
xcrun simctl install "$SIMULATOR_UDID" "$APP"
xcrun simctl status_bar "$SIMULATOR_UDID" override --time 09:41 --batteryState charged --batteryLevel 100 > /dev/null 2>&1
ac -storageRoot bos -resetStorage; cek ilk-acilis 8
xcrun simctl terminate "$SIMULATOR_UDID" $kimlik
# Siyah sayfada sarı notun, açık kartın ve fotoğrafın üstündeki yazı.
dene -only-testing:OwlLunaTests/PageLightsTests
dene -only-testing:OwlLunaUITests/PageLightsUITests
# Aynı tuvali, çizimi ve dışa aktarmayı deneyen eski testler.
eski=(UnseenInkTests HighlighterCanvasTests EvenHighlightCanvasTests EvenHighlightsTests GoneInkFlagTests ReusedCanvasTests LineSmoothnessCanvasTests InkRestyleCanvasTests
  InkLassoTests HeldStrokeTests CanvasRestTests ZoomWindowTests SecondScreenCanvasTests PageItemTests PageSVGTests SVGExportTests InkSVGTests PDFExportTests TimelapseTests
  InkArrivalTests EditorPlaceCanvasTests LoneFingerHoldTests AppearanceTests WhiteboardModelTests HoldInkTests)
ozet "${eski[@]/#/-only-testing:OwlLunaTests/}"
# Fotoğraf seçicinin onay düğmesi ve kalem kutusunun denetimi.
dene -only-testing:OwlLunaUITests/EditorModesUITests/testAStickerOfYourOwnIsMadeFromAPhoto -only-testing:OwlLunaUITests/HeldMenuUITests/testHoldingYourOwnStickerOpensItsMenuWithoutPlacingIt
dene -only-testing:OwlLunaUITests/ToolTrayUITests/testThePensTheEraserAndTheShortcutsStandInTheTray
