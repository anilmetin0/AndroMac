#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Moves iroh to its latest release in both apps together: the library and its checksum in
# macos/Package.swift, the generated Swift file beside it, iroh-android on the phone, and the
# license texts both apps carry. Needs cargo for those.
#
# The updates workflow opens a pull request with this change when a new release is out; this script
# is for doing it by hand. Build both apps before you commit it.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="https://github.com/n0-computer/iroh-ffi"
tag="$(curl -fsSLI --retry 3 -o /dev/null -w '%{url_effective}' "$REPO/releases/latest")"
tag="${tag##*/}"
[[ "$tag" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || { echo "unexpected iroh tag '$tag'" >&2; exit 1; }
new="${tag#v}"
old="$(sed -nE 's|.*iroh-ffi/releases/download/v([0-9.]+)/.*|\1|p' macos/Package.swift)"
if [[ "$new" == "$old" ]]; then
  echo "iroh is already at $new."
  exit 0
fi
# The phone's library comes out a little later than the Mac's. Both apps move together or not at all.
curl -fsSLI --retry 3 -o /dev/null \
  "https://repo1.maven.org/maven2/computer/iroh/iroh-android/$new/iroh-android-$new.pom" \
  || { echo "iroh $new is not on Maven Central yet."; exit 0; }

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
git clone -q --depth 1 --branch "$tag" "$REPO" "$dir/iroh-ffi"
curl -fsSL --retry 3 -o "$dir/IrohLib.zip" "$REPO/releases/download/$tag/IrohLib.xcframework.zip"
sum="$(shasum -a 256 "$dir/IrohLib.zip" | cut -d' ' -f1)"

cp "$dir/iroh-ffi/IrohLib/Sources/IrohLib/IrohLib.swift" macos/Sources/IrohLib/IrohLib.swift
OLD="$old" NEW="$new" SUM="$sum" python3 - <<'PY'
import os, re
from pathlib import Path

old, new = os.environ["OLD"], os.environ["NEW"]
def edit(path, *pairs):
    file = Path(path)
    text = file.read_text()
    for pattern, value in pairs:
        text, count = re.subn(pattern, value, text)
        assert count, f"{path}: nothing matches {pattern}"
    file.write_text(text)

was = re.escape(old)
edit("macos/Package.swift", (rf"download/v{was}/IrohLib", f"download/v{new}/IrohLib"),
     (r'(IrohLib\.xcframework\.zip",\s*checksum: ")[0-9a-f]{64}', rf"\g<1>{os.environ['SUM']}"))
edit("android/app/build.gradle.kts", (rf"iroh-android:{was}\b", f"iroh-android:{new}"))
edit("licenses/THIRD-PARTY-NOTICES.md", (rf"iroh {was}\b", f"iroh {new}"), (rf"iroh-ffi/tree/v{was}\b", f"iroh-ffi/tree/v{new}"))
PY
python3 scripts/iroh-licenses.py "$dir/iroh-ffi"
echo "iroh is now $new."
