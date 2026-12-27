#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Moves Casks/andromac.rb to the stable release v<VERSION> with its DMG's checksum. Until then Homebrew
# keeps installing the version before, which is out and verified. Run it after the build that publishes
# v<VERSION>, and again after a re-published one, then commit it as "chore(cask): <VERSION>".
#
# The hash comes from the release's SHA256SUMS.txt and is checked against the DMG the release
# serves. CI does not do this itself: its commit would be unsigned, start no workflow and put main
# ahead of the maintainer's copy.
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(tr -d '[:space:]' < VERSION)"
dmg="AndroMac-$version-macOS-arm64.dmg"
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

gh release download "v$version" --pattern SHA256SUMS.txt --pattern "$dmg" --dir "$dir"
sha="$(awk -v f="$dmg" '{ n = $2; sub(/^\*/, "", n) } n == f { print $1 }' "$dir/SHA256SUMS.txt")"
[[ "$sha" =~ ^[0-9a-f]{64}$ ]] || { echo "SHA256SUMS.txt of v$version has no hash for $dmg" >&2; exit 1; }
actual="$(shasum -a 256 "$dir/$dmg" | awk '{ print $1 }')"
[[ "$actual" == "$sha" ]] || { echo "$dmg is $actual, SHA256SUMS.txt says $sha" >&2; exit 1; }

sed -i '' -E "s/^  version .*/  version \"$version\"/; s/^  sha256 .*/  sha256 \"$sha\"/" Casks/andromac.rb
for line in "  version \"$version\"" "  sha256 \"$sha\""; do
  grep -qx "$line" Casks/andromac.rb || { echo "Casks/andromac.rb has no line for:$line" >&2; exit 1; }
done
echo "Casks/andromac.rb now pins $sha for $version."
