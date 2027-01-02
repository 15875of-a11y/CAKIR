#!/bin/bash
# Bu turda denenecekler. Atölye derlemeden sonra çağırır; ekran görüntüleri $CIKTI klasörüne konur.
set -uo pipefail
kimlik=com.cakir.not
cek() { sleep "${2:-2}"; xcrun simctl io "$SIMULATOR_UDID" screenshot --type=jpeg "$CIKTI/$1.jpg" > /dev/null 2>&1; }
dene() { TEST_RUNNER_TUR_CIKTI="$CIKTI" xcodebuild test-without-building -xctestrun "$XCTESTRUN" -destination "id=$SIMULATOR_UDID" "$@" 2>&1 \
  | grep -E "^Test Case .*(passed|failed)|error:|Executed|TEST |✘|✔ (Suite|Test run)" | tail -120; }
ac() { xcrun simctl launch --terminate-running-process "$SIMULATOR_UDID" $kimlik -AppleLanguages "(tr)" -AppleLocale tr_TR "$@" > /dev/null; }
xcrun simctl install "$SIMULATOR_UDID" "$APP"
xcrun simctl status_bar "$SIMULATOR_UDID" override --time 09:41 --batteryState charged --batteryLevel 100 > /dev/null 2>&1
ac -storageRoot tur -resetStorage -seedLibrary 4 -seedHandwriting
cek kitaplik 9
for an in 700 1600 1850; do ac -splashFreeze $an; cek "acilis-$an" 4; done
xcrun simctl ui "$SIMULATOR_UDID" appearance dark
ac -splashFreeze 1600; cek acilis-koyu 4
ac -storageRoot tur; cek kitaplik-koyu 6
xcrun simctl ui "$SIMULATOR_UDID" appearance light
xcrun simctl terminate "$SIMULATOR_UDID" $kimlik
birim=""; for sinif in ReadyPaperTests PaperShelfTests PaperParityTests PagePaperTests PaperDrawerTests AppearanceTests FunctionPlotTests ReadyItemTests \
  PenDrawingTests HoldInkTests InkWordTests ToolPresetTests TrayPlaceTests TrayLaneTests ZoomControlTests EditorBarTests PluralTests; do birim="$birim -only-testing:OwlLunaTests/$sinif"; done
dene $birim
dene -only-testing:OwlLunaUITests/ReadyPaperUITests -only-testing:OwlLunaUITests/PenTrayUITests -only-testing:OwlLunaUITests/HoldInkUITests \
  -only-testing:OwlLunaUITests/PageDragUITests -only-testing:OwlLunaUITests/OwnPaperUITests
