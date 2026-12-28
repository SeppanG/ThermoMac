#!/bin/bash
# Crea dist/ThermoMac-<versione>-b<build>.pkg, che installa l'app e il servizio per le ventole.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(cat VERSION)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
LABEL="io.github.seppang.thermomac.helper"
./build.sh

ROOT="build/pkgroot"
rm -rf dist && mkdir -p dist "$ROOT/Applications" "$ROOT/Library/PrivilegedHelperTools" "$ROOT/Library/LaunchDaemons"
cp -R build/ThermoMac.app "$ROOT/Applications/"
install -m 755 build/ThermoMacHelper "$ROOT/Library/PrivilegedHelperTools/$LABEL"
install -m 644 "packaging/$LABEL.plist" "$ROOT/Library/LaunchDaemons/$LABEL.plist"
xattr -cr "$ROOT"          # niente file "._" nel pacchetto
export COPYFILE_DISABLE=1

# Installa sempre in /Applications, anche se esiste un'altra copia dell'app altrove.
pkgbuild --analyze --root "$ROOT" build/components.plist
plutil -replace 0.BundleIsRelocatable -bool NO build/components.plist
# Installa sempre l'app del pacchetto: altrimenti macOS salterebbe in silenzio l'app, ma non il servizio,
# quando sul Mac c'è una build con un numero più alto.
plutil -replace 0.BundleIsVersionChecked -bool NO build/components.plist

PKG="dist/ThermoMac-$VERSION-b$BUILD.pkg"
pkgbuild --root "$ROOT" \
  --component-plist build/components.plist \
  --scripts packaging/scripts \
  --ownership recommended \
  --identifier io.github.seppang.thermomac.pkg \
  --version "$VERSION.$BUILD" \
  --install-location / \
  build/con-utente.pkg

# Privacy: pkgbuild scrive nell'indice il nome dell'utente che compila. L'archivio si ricrea senza.
mkdir build/flat
(cd build/flat && xar -xf ../con-utente.pkg && xar --distribution --compression none -cf "../../$PKG" *)
if xar --dump-toc=- -f "$PKG" | grep -E "<(user|group)>"; then echo "L'indice del pacchetto contiene l'utente"; exit 1; fi
echo "Pacchetto: $(pwd)/$PKG"
