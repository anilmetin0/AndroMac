#!/bin/bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Packs build/AndroMac.app into build/<name>.dmg, with the Applications link people drag it to.
# An app signed with the Developer ID also gets its image signed, notarized by Apple and stapled,
# so macOS opens it without asking for anything. That needs, besides build.sh's CODESIGN_*:
#   NOTARY_KEY      path of the App Store Connect API key (.p8)
#   NOTARY_KEY_ID   its id
#
# Usage:  macos/scripts/make-dmg.sh AndroMac-2.0.0-macOS
set -euo pipefail
cd "$(dirname "$0")/../build"

DMG="${1:?name of the image, without .dmg}.dmg"
codesign --verify --deep --strict --verbose=2 AndroMac.app
test -x AndroMac.app/Contents/MacOS/scrcpy

root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
ditto AndroMac.app "$root/AndroMac.app"
ln -s /Applications "$root/Applications"
hdiutil create -volname AndroMac -srcfolder "$root" -ov -format ULMO "$DMG"

[[ "${CODESIGN_IDENTITY:-}" == "Developer ID Application:"* ]] || exit 0

codesign --sign "$CODESIGN_IDENTITY" ${CODESIGN_KEYCHAIN:+--keychain "$CODESIGN_KEYCHAIN"} --timestamp "$DMG"
auth=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID")
# notarytool exits 0 for a refused image too, so the status is read from its answer.
answer="$(xcrun notarytool submit "$DMG" "${auth[@]}" --wait --timeout 25m --output-format json)"
echo "$answer"
if [[ "$(plutil -extract status raw - <<< "$answer")" != Accepted ]]; then
    xcrun notarytool log "$(plutil -extract id raw - <<< "$answer")" "${auth[@]}" || true
    exit 1
fi
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
