#!/bin/bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Signs the Google Play bundle with the key GitHub's APK and Google Play share, in place of the debug
# key Gradle put on it.
#
# Usage:  scripts/sign-aab.sh <aab>
# Needs ANDROID_PLAY_KEYSTORE_PATH and ANDROID_PLAY_KEYSTORE_PASSWORD; the alias is "andromac".
set -euo pipefail

AAB="$1"
JARSIGNER="${JAVA_HOME:+$JAVA_HOME/bin/}jarsigner"

# zip matches the names itself, so one in the bundle never becomes an argument. 12: nothing to delete.
zip -q -d "$AAB" 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC' 'META-INF/MANIFEST.MF' >/dev/null || [ $? -eq 12 ]
"$JARSIGNER" -keystore "$ANDROID_PLAY_KEYSTORE_PATH" -storepass:env ANDROID_PLAY_KEYSTORE_PASSWORD \
    -sigalg SHA384withRSA -digestalg SHA-384 "$AAB" andromac >/dev/null
result="$("$JARSIGNER" -verify "$AAB")"
grep -q "jar verified" <<<"$result" || { echo "$AAB is not signed: $result" >&2; exit 1; }
echo "✓ signed for Google Play: $AAB"
