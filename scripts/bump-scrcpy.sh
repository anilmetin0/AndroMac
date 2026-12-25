#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Moves the bundled scrcpy (and the adb it ships) to its latest release: the pinned version and
# hash in macos/scripts/fetch-scrcpy.sh and the versions in licenses/THIRD-PARTY-NOTICES.md. The hash comes
# from the release's SHA256SUMS.txt; fetch-scrcpy.sh checks it again when the app is built.
# Commit the change as "fix(macos): bundle scrcpy <version>".
#
# The updates workflow opens a pull request with this change when a new release is out; this script
# is for doing it by hand.
set -euo pipefail
cd "$(dirname "$0")/.."

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
gh api repos/Genymobile/scrcpy/releases/latest > "$dir/release.json"
tag="$(jq -r .tag_name "$dir/release.json")"
[[ "$tag" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || { echo "unexpected scrcpy tag '$tag'" >&2; exit 1; }
gh release download "$tag" --repo Genymobile/scrcpy --pattern SHA256SUMS.txt --dir "$dir"
version="$(python3 .github/scripts/bump-scrcpy.py "$dir/SHA256SUMS.txt" < "$dir/release.json")"
if [[ -z "$version" ]]; then
  echo "scrcpy is already at ${tag#v}."
else
  echo "scrcpy is now $version. Check it with macos/scripts/fetch-scrcpy.sh, then commit."
fi
