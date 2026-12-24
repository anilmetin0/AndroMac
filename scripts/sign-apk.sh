#!/bin/bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Signs a release APK with both Android keys, so AndroMac from GitHub and from Google Play count
# as the same app and install over each other.
#
# The key of 1.x is EC, which Google Play does not take, so 2.0 moved to an RSA key. The APK
# carries the proof that the old key handed over to the new one (its lineage): copies signed with
# the old key alone accept it as an update.
#
# Usage:  scripts/sign-apk.sh <apk>
# Needs ANDROID_KEYSTORE_PATH and ANDROID_KEYSTORE_PASSWORD (the old key), ANDROID_PLAY_KEYSTORE_PATH
# and ANDROID_PLAY_KEYSTORE_PASSWORD (the new one). Both use the alias "andromac".
set -euo pipefail

APK="$1"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
TOOLS="$(find "$SDK/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)"
WORK="$(mktemp -d)"
trap 'rm -f "$WORK/lineage"; rmdir "$WORK"' EXIT

OLD=(--ks "$ANDROID_KEYSTORE_PATH" --ks-key-alias andromac --ks-pass env:ANDROID_KEYSTORE_PASSWORD)
NEW=(--ks "$ANDROID_PLAY_KEYSTORE_PATH" --ks-key-alias andromac --ks-pass env:ANDROID_PLAY_KEYSTORE_PASSWORD)

"$TOOLS/apksigner" rotate --out "$WORK/lineage" --old-signer "${OLD[@]}" --new-signer "${NEW[@]}"
# 28: every Android the app runs on (10 and later) understands the handover.
"$TOOLS/apksigner" sign --lineage "$WORK/lineage" --rotation-min-sdk-version 28 \
    "${OLD[@]}" --next-signer "${NEW[@]}" "$APK"

signers="$("$TOOLS/apksigner" verify -v --print-certs --min-sdk-version 29 "$APK")"
grep -q "key algorithm: RSA" <<<"$signers" || { echo "$APK does not carry the new key" >&2; exit 1; }
echo "✓ signed with both keys: $APK"
