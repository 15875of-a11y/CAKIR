#!/bin/bash
# Kullanım: ipa.sh <xcarchive> <çıktı.ipa>
# Arşivden imzasız bir IPA yapar. İmzayı kurulum aracı, kullanan kişinin kendi Apple hesabıyla atar.
# Ana ekran parçacıkları ayrı bir kimlik istediği ve ücretsiz hesapta kimlik sayısı sınırlı olduğu için pakete konmaz.
set -euo pipefail
arsiv="$1"; cikti="$2"
is=$(mktemp -d)
mkdir -p "$is/Payload"
cp -R "$arsiv/Products/Applications/OwlLuna.app" "$is/Payload/CakirNot.app"
rm -rf "$is/Payload/CakirNot.app/PlugIns" "$is/Payload/CakirNot.app/_CodeSignature"
rm -f "$cikti"
(cd "$is" && /usr/bin/zip -qry "$cikti" Payload)
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' -c 'Print :CFBundleShortVersionString' -c 'Print :CFBundleVersion' -c 'Print :MinimumOSVersion' "$is/Payload/CakirNot.app/Info.plist"
ls -la "$cikti"
