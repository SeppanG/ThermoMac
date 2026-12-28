#!/bin/bash
# Rimuove ThermoMac. Uso: sudo /Applications/ThermoMac.app/Contents/Resources/uninstall.sh
[ "$(id -u)" = 0 ] || { echo "Serve sudo / Run with sudo"; exit 1; }
LABEL="io.github.seppang.thermomac.helper"
pkill -x ThermoMac
# Alla chiusura il servizio restituisce le ventole a macOS.
launchctl bootout "system/$LABEL" 2>/dev/null
rm -f "/Library/LaunchDaemons/$LABEL.plist" "/Library/PrivilegedHelperTools/$LABEL"
rm -rf "/Library/Application Support/ThermoMac" /Applications/ThermoMac.app
pkgutil --forget io.github.seppang.thermomac.pkg >/dev/null 2>&1
echo "ThermoMac rimosso / removed."
