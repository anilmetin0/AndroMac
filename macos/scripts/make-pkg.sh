#!/bin/bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Builds the Mac App Store edition and packs it for App Store Connect (docs/RELEASING.md, "Mac App Store").
#
#   APPSTORE_IDENTITY   "Apple Distribution: … (4FHPU4QAXA)"
#   INSTALLER_IDENTITY  "Mac Installer Distribution: … (4FHPU4QAXA)", or its older name "3rd Party Mac Developer Installer: …"
#   APPSTORE_PROFILE    path of the Mac App Store Connect provisioning profile of dev.andromac
#   ANDROMAC_BUILD      a build number App Store Connect has not seen yet
#
# Usage:  macos/scripts/make-pkg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM=4FHPU4QAXA
for identity in "${APPSTORE_IDENTITY:?}" "${INSTALLER_IDENTITY:?}"; do
    [[ "$identity" == *"($TEAM)" ]] || { echo "Not a certificate of team $TEAM: $identity"; exit 1; }
done
ANDROMAC_BUILD="${ANDROMAC_BUILD:?}" ANDROMAC_APPSTORE=1 CODESIGN_IDENTITY="$APPSTORE_IDENTITY" \
    CODESIGN_PROFILE="${APPSTORE_PROFILE:?}" ./build.sh release
APP=build/appstore/AndroMac.app
codesign --verify --deep --strict --verbose=2 "$APP"
[[ "$(codesign -dv "$APP" 2>&1)" == *"TeamIdentifier=$TEAM"* ]] # no pipe: grep -q would end codesign early, a failure under pipefail
CLOSED=$(find "$APP" ! -perm -o=r)
[[ -z "$CLOSED" ]] || { echo "App Store Connect rejects files not everyone can read (90255): $CLOSED"; exit 1; }
PKG="build/appstore/AndroMac-$(tr -d '[:space:]' < ../VERSION)-$ANDROMAC_BUILD.pkg"
xcrun productbuild --component "$APP" /Applications --sign "$INSTALLER_IDENTITY" "$PKG"
pkgutil --check-signature "$PKG"
echo "Ready: macos/$PKG. Send it with Apple's Transporter app."
