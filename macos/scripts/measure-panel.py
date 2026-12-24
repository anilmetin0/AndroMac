#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
"""Measures a screenshot of the menu bar panel against Control Center's geometry (SPEC below).

Usage: uv run --with pillow --with numpy macos/scripts/measure-panel.py <panel.png> [--two-phones] [--compact [--folded folded.png] [--max-height points]]

The screenshot is one panel window from `screencapture -o -l <window>` while it is key,
on a Retina display (2 px = 1 pt), in dark appearance: the layout is the same in light, where
a module and the panel differ by 2–3 levels of lightness and no edge can be found reliably. It prints PASS/FAIL per value and exits 1 on any FAIL.
"""
import sys

import numpy as np
from PIL import Image

SCALE = 2.0
SPEC = {  # measured from Control Center on macOS 27 (images/95.png), in pt
    "module": (62.5, 1.0),
    "gap": (13.5, 1.0),
    "track": (138.5, 1.5),  # two modules and the gap between them
    # pt down a module's right edge before its outline runs straight (within 1 px), found the
    # same way (`corner`) on Control Center: Display 19, Sound 22.5, the Wi-Fi tile 24.5.
    "corner_wide": (20.5, 2.0),
    "corner_tile": (24.5, 1.5),
    "circle": (36.0, 1.0),
    "circle_contrast": 30,  # luminance difference between the icon circle and its module
    "segment_saturation": 0.25,  # the selected phone segment stays neutral
}


def luminance(img):
    a = np.asarray(img.convert("RGB")).astype(float)
    return 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2], a


def runs(mask, min_len):
    """Start and end (exclusive) of each True run at least min_len long."""
    out, start = [], None
    for i, v in enumerate(list(mask) + [False]):
        if v and start is None:
            start = i
        elif not v and start is not None:
            if i - start >= min_len:
                out.append((start, i))
            start = None
    return out


def modules(lum, x0, x1, bg, threshold=3):
    """Vertical runs that differ from the panel background in the band x0..x1."""
    band = np.median(lum[:, x0:x1], axis=1)
    # The track's darkened cover can match the background's lightness; its colour still shows.
    sat = np.median(SAT[:, x0:x1], axis=1)
    module = (np.abs(band - bg) > threshold) | (sat > 0.12)
    return runs(module, int(40 * SCALE))


def corner(lum, a, w, bg):
    """pt from a module's top (row a, where its straight top edge starts) down its right edge until
    the outline, the darkest pixel of the row in the panel's right sixth, is within 1 px of where
    it ends up. On 95.png, with each module's top found the same way: Display 19, Sound 22.5,
    Wi-Fi 24.5. Not on the media module: its artwork has no outline to follow."""
    x0 = int(w * 0.83)
    edges = []
    for y in range(a, a + int(45 * SCALE)):
        band = lum[y, x0:w - 6]
        edges.append(x0 + int(np.argmin(band)) if band.min() < bg - 4 else -1)
    final = max(edges)
    return next(i for i, x in enumerate(edges) if x >= final - 1) / SCALE


def main():
    path = sys.argv[1]
    two_phones = "--two-phones" in sys.argv
    lum, rgb = luminance(Image.open(path))
    global SAT
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    SAT = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    h, w = lum.shape
    bg = float(np.median(lum[int(h * 0.2):int(h * 0.8), 2:8]))  # the panel's own edge
    results = []

    def check(name, value, target, tol):
        ok = abs(value - target) <= tol
        results.append(ok)
        print(f"{'PASS' if ok else 'FAIL'}  {name:28s} {value:7.1f} pt  (target {target} ±{tol})")

    if "--compact" in sys.argv:
        # Look for four simultaneous horizontal chords, independent of the header height.
        check("width", w / SCALE, 330, 0)
        height = h / SCALE
        check("whole-point height", height, round(height), 0)
        if "--folded" in sys.argv:
            with Image.open(sys.argv[sys.argv.index("--folded") + 1]) as folded:
                grew = folded.width == w and folded.height < h
                results.append(grew)
                print(f"{'PASS' if grew else 'FAIL'}  disclosure {folded.height / SCALE:g} → {height:g} pt")
        if "--max-height" in sys.argv:
            limit = float(sys.argv[sys.argv.index("--max-height") + 1])
            results.append(height <= limit)
            print(f"{'PASS' if height <= limit else 'FAIL'}  visible screen limit {limit:g} pt")
        chords = []
        for y in range(int(48 * SCALE), min(h, int(180 * SCALE))):
            line = lum[y]
            base = np.median(line[6:16])
            spans = runs(abs(line - base) > 9, int(28 * SCALE))
            if len(spans) == 4:
                chords.append((y, spans))
        if not chords:
            sys.exit("FAIL  no single row of four shortcuts")
        mid, spans = max(chords, key=lambda item: sum(b - a for a, b in item[1]))
        for i, (a, b) in enumerate(spans):
            check(f"shortcut {i + 1} diameter", (b - a) / SCALE, 40, 1)
            check(f"shortcut {i + 1} centre", (a + b) / (2 * SCALE), 47.25 + i * 78.5, 1)
        # A playing track spans most of the panel. The slider is much shorter vertically.
        band = np.median(lum[mid:, int(80 * SCALE):int(250 * SCALE)], axis=1)
        edge = np.median(lum[mid:, 6:16], axis=1)
        tracks = runs(abs(band - edge) > 3, int(60 * SCALE))
        if tracks and tracks[0][0] < 80 * SCALE:
            a, b = tracks[0]
            check("track", (b - a) / SCALE, 92, 1)
        else:
            print("SKIP  no media surface detected")
        sys.exit(0 if all(results) else 1)

    # Band through the middle of the left tiles, away from their rounded ends.
    found = modules(lum, int(w * 0.25), int(w * 0.28), bg)
    pts = [((b - a) / SCALE, a, b) for a, b in found]
    top = []
    for size, a, b in pts:
        if a < h * 0.6:
            top.append((size, a, b))
    if two_phones:
        # The segmented control is shorter than a module: found on its own, above the phone box.
        seg = runs((np.abs(np.median(lum[:top[0][1], int(w * 0.25):int(w * 0.28)], axis=1) - bg) > 3), int(20 * SCALE))[0]
        seg = (0, *seg)
        y = (seg[1] + seg[2]) // 2
        row = rgb[seg[1]:seg[2], int(w * 0.2):int(w * 0.8)] / 255.0
        mx, mn = row.max(axis=2), row.min(axis=2)
        sat = float(np.percentile(np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0), 95))
        ok = sat <= SPEC["segment_saturation"]
        results.append(ok)
        print(f"{'PASS' if ok else 'FAIL'}  {'selected segment saturation':28s} {sat:7.2f}     (max {SPEC['segment_saturation']})")
    # With nothing playing there is no track: Sound follows the tiles, and its slot stays empty.
    if len(top) >= 4 and top[3][0] < 100:
        top.insert(3, None)
    names = ["phone box", "tile row 1", "tile row 2", "track", "sound"]
    for i, module in enumerate(top[:5]):
        name = names[i] if i < len(names) else f"module {i}"
        if module is None:
            print(f"SKIP  {name:28s} nothing playing")
            continue
        size, a, b = module
        if name == "track":
            check(name, size, *SPEC["track"])
        else:
            check(name + " height", size, *SPEC["module"])
    # Gaps between modules that sit in one group (the separators' gaps are their own).
    for i in range(len(top[:3]) - 1):
        check(f"gap {names[i]} → {names[i + 1]}", (top[i + 1][1] - top[i][2]) / SCALE, *SPEC["gap"])
    if len(top) >= 5 and top[3] is not None:
        check("gap track → sound", (top[4][1] - top[3][2]) / SCALE, *SPEC["gap"])

    # Corners, on the right edge, where every module meets the panel's column.
    for name, i, key in [("phone box", 0, "corner_wide"), ("tile row 1", 1, "corner_tile"),
                         ("sound", 4, "corner_wide")]:
        if i < len(top):
            check(f"{name} corner extent", corner(lum, top[i][1], w, bg), *SPEC[key])

    # Icon circle in the first tile: the run brighter (or darker) than the tile's fill.
    size, a, b = top[1]
    mid = (a + b) // 2
    # From x = 8: the window's own edge (x 0..1) is transparent, and the tile starts past it.
    left = next(x for x in range(8, w // 3) if abs(lum[mid, x] - bg) > 3)
    fill = float(np.median(lum[mid, left + 4:left + 12]))
    # The widest chord near the middle row: the run's middle need not be the circle's.
    chords = []
    for y in range(mid - 12, mid + 13):
        found_ = runs(np.abs(lum[y, left:left + int(60 * SCALE)] - fill) > 12, int(20 * SCALE))
        if found_:
            chords.append((found_[0][1] - found_[0][0], y, found_[0]))
    circle = [max(chords)[2]] if chords else []
    if chords:
        mid = max(chords)[1]
    if circle:
        c0, c1 = circle[0]
        check("icon circle diameter", (c1 - c0) / SCALE, *SPEC["circle"])
        inner = float(np.median(lum[mid - 6:mid + 6, left + c0 + 4:left + c0 + 10]))
        contrast = abs(inner - fill)
        ok = contrast >= SPEC["circle_contrast"]
        results.append(ok)
        print(f"{'PASS' if ok else 'FAIL'}  {'icon circle contrast':28s} {contrast:7.1f}     (min {SPEC['circle_contrast']})")
    else:
        results.append(False)
        print("FAIL  icon circle                    not found")

    print(f"\n{sum(results)}/{len(results)} passed")
    sys.exit(0 if all(results) else 1)


if __name__ == "__main__":
    main()
