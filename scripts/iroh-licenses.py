#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
"""Writes licenses/THIRD-PARTY-IROH.txt: every Rust crate in iroh's library, with its license text.

    scripts/iroh-licenses.py <checkout of n0-computer/iroh-ffi at the tag the apps use>

Needs cargo. scripts/bump-iroh.sh runs it when iroh's version changes.
"""
import glob
import os
import re
import subprocess
import sys

VERSION = subprocess.run(["git", "describe", "--tags", "--exact-match"], cwd=sys.argv[1],
                         capture_output=True, text=True, check=True).stdout.strip().lstrip("v")
TARGETS = ["aarch64-apple-darwin", "aarch64-linux-android", "armv7-linux-androideabi", "x86_64-linux-android"]
crates = set()
for target in TARGETS:
    tree = subprocess.run(
        ["cargo", "tree", "--locked", "-e", "normal", "--target", target, "--prefix", "none", "-f", "{p}|{l}|{r}"],
        cwd=sys.argv[1], capture_output=True, text=True, check=True).stdout
    for line in tree.splitlines():
        package, license_, source = line.replace(" (*)", "").split("|")
        crates.add((package.split()[0], package.split()[1].lstrip("v"), license_, source))

sources = glob.glob(os.path.expanduser("~/.cargo/registry/src/*"))
texts, rows = {}, []
for name, version, license_, source in sorted(crates):
    files = [f for base in sources for f in sorted(glob.glob(f"{base}/{name}-{version}/*"))
             if os.path.isfile(f) and re.match(r"(?i)(licen[sc]e|copying|notice|unlicense|copyright)", os.path.basename(f))]
    if "MIT" in license_ and " AND " not in license_:       # of a choice, MIT is the one taken
        files = [f for f in files if "mit" in os.path.basename(f).lower()] or files
    numbers = []
    for f in files:
        text = "\n".join(line.rstrip() for line in open(f, encoding="utf-8", errors="replace").read().strip().splitlines())
        numbers.append(texts.setdefault(" ".join(text.split()), (len(texts) + 1, text))[0])
    rows.append(f"{name} {version}\n    {license_}\n    {source}\n    " +
                ("text " + ", ".join(map(str, sorted(set(numbers)))) if numbers else "no text in the package; the license named above applies"))

with open(os.path.join(os.path.dirname(__file__), "..", "licenses", "THIRD-PARTY-IROH.txt"), "w", encoding="utf-8") as out:
    out.write(f"The library of iroh {VERSION} (https://github.com/n0-computer/iroh-ffi) contains these Rust crates.\n"
              "Where a crate offers a choice of licenses, it is used under the MIT License. The source of every\n"
              "crate, also of those under the Mozilla Public License 2.0, is at the address below its name and on\n"
              "https://crates.io. Mozilla Public License 2.0: https://www.mozilla.org/MPL/2.0/\n\n")
    out.write("\n\n".join(rows))
    for number, text in texts.values():
        out.write(f"\n\n{'=' * 80}\nText {number}\n{'=' * 80}\n\n{text}")
    out.write("\n")
print(len(rows), "crates,", len(texts), "texts")
