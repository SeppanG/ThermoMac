#!/bin/bash
# Compila build/ThermoMac.app e build/ThermoMacHelper (universali: Intel + Apple Silicon).
# Serve Xcode o i Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(cat VERSION)"
# Numero di build: cresce a ogni commit, per distinguere le prove con la stessa versione
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
APP="build/ThermoMac.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

BINS=()
for ARCH in x86_64 arm64; do
  TRIPLE="$ARCH-apple-macosx13.0"
  swift build -c release --triple "$TRIPLE"
  BINS+=("$(swift build -c release --triple "$TRIPLE" --show-bin-path)")
done
lipo -create "${BINS[@]/%//ThermoMac}" -output "$APP/Contents/MacOS/ThermoMac"
lipo -create "${BINS[@]/%//ThermoMacHelper}" -output build/ThermoMacHelper

# Privacy: le informazioni di debug contengono i percorsi del Mac che compila, con il nome dell'utente.
for BIN in "$APP/Contents/MacOS/ThermoMac" build/ThermoMacHelper; do
  /usr/bin/strip -S "$BIN"
  if LC_ALL=C grep -qaF "$HOME" "$BIN"; then echo "$BIN contiene percorsi personali ($HOME)"; exit 1; fi
done

iconutil -c icns Resources/ThermoMac.iconset -o "$APP/Contents/Resources/ThermoMac.icns"
install -m 644 Resources/LogoSeppanG.png Resources/SimboloClaude.png "$APP/Contents/Resources/"
# La licenza MIT chiede di accompagnare ogni copia del programma.
install -m 644 LICENSE "$APP/Contents/Resources/LICENSE"
# La scheda Informazioni mostra le novità: la versione che si compila deve esserci.
for FILE in CHANGELOG.md CHANGELOG.en.md; do
  grep -qxF "## $VERSION" "$FILE" || { echo "Manca la versione $VERSION in $FILE"; exit 1; }
  install -m 644 "$FILE" "$APP/Contents/Resources/$FILE"
done
install -m 755 packaging/uninstall.sh "$APP/Contents/Resources/uninstall.sh"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.seppang.thermomac</string>
  <key>CFBundleName</key><string>ThermoMac</string>
  <key>CFBundleDisplayName</key><string>ThermoMac</string>
  <key>CFBundleExecutable</key><string>ThermoMac</string>
  <key>CFBundleIconFile</key><string>ThermoMac</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 SeppanG, licenza MIT</string>
</dict></plist>
PLIST

# La firma è "ad hoc" (-): un certificato Apple Development contiene l'email dello sviluppatore
# e non va messo in un pacchetto pubblico. Per usarne uno: THERMOMAC_SIGN="nome" ./build.sh
IDENTITY="${THERMOMAC_SIGN:--}"
codesign --force --sign "$IDENTITY" --identifier io.github.seppang.thermomac.helper build/ThermoMacHelper
codesign --force --sign "$IDENTITY" "$APP"
echo "Pronto: $(pwd)/$APP (versione $VERSION, build $BUILD)"
