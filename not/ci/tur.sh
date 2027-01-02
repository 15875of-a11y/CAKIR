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
# Metinler ve ayarlar değişti: Türkçe ekranlar, eşzamanlama bölümü ve klasörler.
dene -only-testing:OwlLunaUITests/LocalizationUITests -only-testing:OwlLunaUITests/SyncUITests -only-testing:OwlLunaUITests/FoldersUITests
# Geniş UI grubunun ilk parçası.
dene -only-testing:OwlLunaUITests/LibraryBarUITests -only-testing:OwlLunaUITests/LibraryListUITests -only-testing:OwlLunaUITests/LibrarySelectionBarUITests \
  -only-testing:OwlLunaUITests/LibraryTopTapUITests -only-testing:OwlLunaUITests/LibraryKeysUITests
dene -only-testing:OwlLunaUITests/NotebookTabsUITests -only-testing:OwlLunaUITests/FindUITests -only-testing:OwlLunaUITests/PDFTextUITests -only-testing:OwlLunaUITests/PictureCropUITests \
  -only-testing:OwlLunaUITests/FingerTapUITests -only-testing:OwlLunaUITests/GreyedOutUndoUITests
