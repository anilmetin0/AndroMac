#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Usage: macos/scripts/update-strings.sh [--check]
#
# English is the base language. This script extracts the strings from the sources with swiftc,
# rewrites en.lproj/Localizable.strings (key = value) and reports the missing/orphaned keys
# for every other .lproj.
#
#   (no flag)    appends the missing keys under "/* TODO translate */" with the English value
#   --check      changes no file, exits 1 if a key is missing in English or Turkish (CI)
#
# The other languages may lag behind: the app shows the English text. To add one, see
# docs/TRANSLATING.md.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."          # macos/
MACOS="$PWD"

# The AndroMacKit module must be importable during extraction.
swift build >/dev/null
BIN="$(swift build --show-bin-path)"
# iroh's C module, which IrohLib imports.
IROH="$(dirname "$(find "$MACOS/.build/artifacts" -path "*macos-arm64*" -name module.modulemap | head -1)")"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The app's sources stand in one folder per area.
APP_SOURCES=()
while IFS= read -r -d '' file; do APP_SOURCES+=("$file"); done < <(find "$MACOS/Sources/AndroMac" -name '*.swift' -not -path '*/AppStore/*' -print0)
# The Mac App Store edition has a few texts of its own; its list of files is in Package.swift.
STORE_SOURCES=()
LEFT_OUT="$(sed -n '/^let notInAppStore = \[/,/^\]/p' "$MACOS/Package.swift" | grep -oE '"[^"]+"' | tr -d '"' | paste -sd '|' -)"
while IFS= read -r file; do STORE_SOURCES+=("$file"); done < <(find "$MACOS/Sources/AndroMac" -name '*.swift' | grep -vE "/Sources/AndroMac/($LEFT_OUT)(/|\$)")
# -c is required: with -typecheck no .stringsdata is written. Let the object files land in TMP.
mkdir "$TMP/store"
cd "$TMP/store"
swiftc -c -swift-version 6 -D APPSTORE \
    -emit-localized-strings -emit-localized-strings-path "$TMP/store" \
    -module-name AndroMac \
    -package-name macos \
    -target "$(uname -m)-apple-macos14.0" \
    -sdk "$(xcrun --show-sdk-path)" \
    -I "$BIN" -I "$BIN/Modules" -I "$IROH" \
    "${STORE_SOURCES[@]}" & store=$!
cd "$TMP"
swiftc -c -swift-version 6 \
    -emit-localized-strings -emit-localized-strings-path "$TMP" \
    -module-name AndroMac \
    -package-name macos \
    -target "$(uname -m)-apple-macos14.0" \
    -sdk "$(xcrun --show-sdk-path)" \
    -I "$BIN" -I "$BIN/Modules" -I "$IROH" \
    "${APP_SOURCES[@]}"
wait "$store"
swiftc -c -application-extension \
    -emit-localized-strings -emit-localized-strings-path "$TMP" \
    -module-name AndroMacShare \
    -target "$(uname -m)-apple-macos14.0" \
    -sdk "$(xcrun --show-sdk-path)" \
    "$MACOS"/ShareExtension/*.swift
swiftc -c -application-extension -parse-as-library \
    -emit-localized-strings -emit-localized-strings-path "$TMP" \
    -module-name AndroMacWidget \
    -target "$(uname -m)-apple-macos14.0" \
    -sdk "$(xcrun --show-sdk-path)" \
    "$MACOS"/WidgetExtension/*.swift "$MACOS"/Sources/AndroMacKit/PhoneSnapshot.swift
cd "$MACOS"

python3 - "$TMP" "${1:-}" <<'PY'
import glob, json, pathlib, re, sys

tmp, flag = pathlib.Path(sys.argv[1]), sys.argv[2]
check = flag == "--check"
if flag and not check:
    raise SystemExit(f"unknown option: {flag}")

keys = set()
for path in glob.glob(str(tmp / "**/*.stringsdata"), recursive=True):
    with open(path, encoding="utf-8") as f:
        for entries in json.load(f).get("tables", {}).values():
            keys.update(e["key"] for e in entries)
keys.discard("")            # a Picker("") with a hidden label — it has no place in .strings
keys.discard("%@")          # a name shown as it is

base = pathlib.Path("Resources/Localization")
english = base / "en.lproj/Localizable.strings"

# Deliberately simple: line-based parsing, because the generated format always puts one
# entry on one line. If a translation file ever writes a multi-line value, this needs to be
# replaced with a real .strings parser.
ENTRY = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;')


def esc(text):
    return text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def unesc(text):
    return text.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def parse(path):
    if not path.exists():
        return {}
    out = {}
    for line in path.read_text(encoding="utf-8").split("\n"):
        m = ENTRY.match(line)
        if m:
            out[unesc(m.group(1))] = unesc(m.group(2))
    return out


ordered = sorted(keys, key=str.lower)

if not check:
    english.parent.mkdir(parents=True, exist_ok=True)
    english.write_text(
        "/* Base language. Do not edit by hand — run macos/scripts/update-strings.sh */\n\n"
        + "".join(f'"{esc(k)}" = "{esc(k)}";\n' for k in ordered),
        encoding="utf-8",
    )
print(f"en.lproj: {len(keys)} keys")

failed = False
for path in sorted(base.glob("*.lproj/Localizable.strings")):
    if path == english and not check:
        continue
    existing = parse(path)
    missing = [k for k in ordered if k not in existing]
    orphan = sorted(set(existing) - keys, key=str.lower)
    name = path.parent.name
    print(f"{name}: {len(existing)} translated, {len(missing)} missing, {len(orphan)} orphaned")
    for k in orphan:
        print(f"    orphaned (not in the code): {k!r}")
    if not missing:
        continue
    for k in missing:
        print(f"    missing: {k!r}")
    if check:
        failed = failed or name in ("en.lproj", "tr.lproj")
    else:
        with path.open("a", encoding="utf-8") as f:
            f.write("\n/* TODO translate */\n")
            f.write("".join(f'"{esc(k)}" = "{esc(k)}";\n' for k in missing))
        print(f"    → {len(missing)} keys added with the English value")

if failed:
    raise SystemExit("translations are missing (--check)")
PY

plutil -lint Resources/Localization/*/Localizable.strings
