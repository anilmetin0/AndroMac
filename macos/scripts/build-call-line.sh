#!/usr/bin/env bash
# Builds CallLine/CallLine.java, the program the Mac runs on the phone during a call, into
# Resources/call-line.jar. Needs a JDK and the Android SDK, so the result is in the repository.
# --check: whether that result says it is from this source, for a Mac without the two.
# --verify: builds it again and compares every byte of the program, in CI.
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCE=CallLine/CallLine.java
JAR=Resources/call-line.jar
SUM=$(shasum -a 256 "$SOURCE" | cut -d' ' -f1)
if [[ "${1:-}" == --check ]]; then
    [[ "$(unzip -p "$JAR" source.sha256)" == "$SUM" ]] || { echo "$JAR is older than $SOURCE: run scripts/build-call-line.sh" >&2; exit 1; }
    exit
fi
# Fixed versions, those of android/app/build.gradle.kts: another d8 may write other bytes.
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
PLATFORM="$SDK/platforms/android-37.2/android.jar"
WORK=$(mktemp -d)
trap 'rm -r "$WORK"' EXIT
javac -nowarn --release 17 -cp "$PLATFORM" -d "$WORK" "$SOURCE"
"$SDK/build-tools/37.0.0/d8" --release --min-api 33 --lib "$PLATFORM" --output "$WORK" "$WORK"/*.class
if [[ "${1:-}" == --verify ]]; then
    unzip -p "$JAR" classes.dex | cmp - "$WORK/classes.dex" || { echo "$JAR is not what $SOURCE builds" >&2; exit 1; }
    [[ "$(unzip -Z1 "$JAR")" == $'classes.dex\nsource.sha256' ]] || { echo "$JAR holds something else too" >&2; exit 1; }
    echo "$JAR is built from $SOURCE"
    exit
fi
echo "$SUM" > "$WORK/source.sha256"
touch -t 198001010000 "$WORK/classes.dex" "$WORK/source.sha256"
if [[ -e "$JAR" ]]; then rm "$JAR"; fi
OUT="$PWD/$JAR"
(cd "$WORK" && zip -qX "$OUT" classes.dex source.sha256)
ls -l "$JAR"
