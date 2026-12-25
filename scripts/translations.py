#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
"""How much of each language is translated, on both platforms.

    scripts/translations.py               update docs/images/translations.svg and docs/TRANSLATING.md
    scripts/translations.py --check       change nothing; fail if those are out of date, a placeholder
                                          is wrong, or a language in COMPLETE has a gap (CI)
    scripts/translations.py add de        start a language: every file it needs, in English
    scripts/translations.py check de      list what is left to translate and what is wrong, in both apps

A text that is missing, or still the English one below a "TODO translate" comment, is not
translated. The apps show the English text for it, so a language can ship before it is finished:
a gap is fine in CI, a text that breaks the build or the app is not.
"""
import os
import pathlib
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent
RES = ROOT / "android/app/src/main/res"
MAC = ROOT / "macos/Resources/Localization"
CHART = ROOT / "docs/images/translations.svg"
GUIDE = ROOT / "docs/TRANSLATING.md"
TODO = "TODO translate"
# Kept at 100% by the maintainer: a text added in English fails CI until it is here too.
COMPLETE = {"tr"}
NAMES = {
    "ar": "العربية", "az": "Azərbaycanca", "bg": "Български", "ca": "Català", "cs": "Čeština", "da": "Dansk",
    "de": "Deutsch", "el": "Ελληνικά", "en": "English", "es": "Español", "fa": "فارسی", "fi": "Suomi",
    "fr": "Français", "he": "עברית", "hi": "हिन्दी", "hu": "Magyar", "id": "Bahasa Indonesia", "it": "Italiano",
    "ja": "日本語", "ko": "한국어", "nb": "Norsk bokmål", "nl": "Nederlands", "pl": "Polski", "pt-BR": "Português (Brasil)",
    "pt-PT": "Português (Portugal)", "ro": "Română", "ru": "Русский", "sk": "Slovenčina", "sv": "Svenska",
    "th": "ไทย", "tr": "Türkçe", "uk": "Українська", "vi": "Tiếng Việt", "zh-CN": "简体中文", "zh-TW": "繁體中文",
}
# The forms a counted noun takes with a whole number (CLDR). A language that is not here has one and other.
FORMS = {
    **dict.fromkeys(("id", "ja", "ko", "th", "vi", "zh-CN", "zh-TW"), ("other",)),
    **dict.fromkeys(("cs", "pl", "ru", "sk", "uk"), ("one", "few", "many", "other")),
    "ar": ("zero", "one", "two", "few", "many", "other"), "he": ("one", "two", "other"), "ro": ("one", "few", "other"),
}
OLD_CODES = {"he": "iw", "id": "in"}
ENTRY = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;')
PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?(@|l*[dus]|\.?\d*f|%)")


def android_dir(code):
    """pt-BR is values-pt-rBR in Android's resource names, and two languages keep their old codes there."""
    return RES / ("values" if code == "en" else "values-" + OLD_CODES.get(code, code).replace("-", "-r"))


def forms(code):
    return FORMS.get(code, ("one", "other"))


def android(code):
    """{name: (text, below the TODO comment)}; each plural form is part of its one text."""
    path = android_dir(code) / "strings.xml"
    if not path.exists():
        return {}
    texts, todo = {}, False
    for node in ET.parse(path, ET.XMLParser(target=ET.TreeBuilder(insert_comments=True))).getroot():
        if node.tag is ET.Comment:
            todo = todo or TODO in node.text
        elif node.get("translatable") != "false":
            texts[node.get("name")] = ("\n".join(part.strip() for part in node.itertext() if part.strip()), todo)
    return texts


def permissions():
    """What macOS shows when it asks for a permission. The English texts are in Info.plist itself."""
    info = plistlib.loads((ROOT / "macos/Resources/Info.plist").read_bytes())
    return {key: text for key, text in info.items() if key.endswith("UsageDescription")}


def plurals(code):
    """{key: {form: text}} of Localizable.stringsdict, for the languages that need more than one and other."""
    path = MAC / f"{code}.lproj/Localizable.stringsdict"
    entries = plistlib.loads(path.read_bytes()) if path.exists() else {}
    return {key: {form: text for part in entry.values() if isinstance(part, dict)
                  for form, text in part.items() if not form.startswith("NS")} for key, entry in entries.items()}


def mac(code):
    texts = {key: (text, False) for key, text in permissions().items()} if code == "en" else {}
    for path in sorted((MAC / f"{code}.lproj").glob("*.strings")):
        todo = False
        for line in path.read_text(encoding="utf-8").split("\n"):
            todo = todo or TODO in line
            if entry := ENTRY.match(line):
                texts[entry[1]] = (entry[2], todo)
    # Forms that are all still English are that one text, so not translated.
    return texts | {key: ("\n".join(dict.fromkeys(parts.values())), True) for key, parts in plurals(code).items()}


def untranslated(base, texts):
    """A language may have more plural forms than English, so each of its lines is compared."""
    return [key for key, (english, _) in base.items()
            if key not in texts or (texts[key][1] and set(texts[key][0].split("\n")) <= set(english.split("\n")))]


def placeholders(text):
    """The arguments a text takes, in order, so that `%2$s … %1$s` equals `%s … %s`. One line is one plural form."""
    out = {(0, name) for name in re.findall(r"\$\{\w+\}", text)}
    for line in text.split("\n"):
        found = [(int(number) if number else None, kind) for number, kind in PLACEHOLDER.findall(line) if kind != "%"]
        out |= {(number or index + 1, kind) for index, (number, kind) in enumerate(found)}
        # A lone % where the English text has none: formatting stops there, and the app with it.
        out |= {(0, "%")} if "%" in PLACEHOLDER.sub("", line) else set()
    return sorted(out)


def wrong_placeholders(base, texts):
    """A plural form may leave the number out, so a translation is wrong only for what it adds, or
    for a text without plural forms, also for what it drops."""
    for key, (text, _) in texts.items():
        if key in base:
            want, got = placeholders(base[key][0]), placeholders(text)
            if set(got) - set(want) or ("\n" not in base[key][0] and got != want):
                yield key


def wrong(code):
    """What would break the build or the app, or never show, in one language."""
    base, texts = {"Android": android("en"), "macOS": mac("en")}, {"Android": android(code), "macOS": mac(code)}
    for name in base:
        for key in wrong_placeholders(base[name], texts[name]):
            yield f"{code}, {name}: the placeholders of {key!r} differ from the English text"
        if code in COMPLETE:
            for key in untranslated(base[name], texts[name]):
                yield f"{code}, {name}: {key!r} is not translated"
    for key in texts["Android"].keys() - base["Android"].keys():
        yield f"{code}, Android: there is no {key!r} in English"
    for key, (text, _) in texts["Android"].items():
        # Quotes around the whole text keep what is inside them.
        if any(re.search(r"""(?<!\\)['"]""", line) for line in text.split("\n") if not re.fullmatch(r'"[^"]*"', line)):
            yield f"{code}, Android: {key!r} has a plain ' or \". Write ’ or \\', and “ ” or \\\""
    counted = [("macOS", key, parts) for key, parts in plurals(code).items()]
    path = android_dir(code) / "strings.xml"
    if path.exists():
        counted += [("Android", node.get("name"), [item.get("quantity") for item in node]) for node in ET.parse(path).iter("plurals")]
    for name, key, parts in counted:
        if left := [form for form in forms(code) if form not in parts]:
            yield f"{code}, {name}: {key!r} needs the plural form {', '.join(left)}"
    for path in sorted((MAC / f"{code}.lproj").glob("*.strings")):
        text = re.sub(r"^\s*/\*.*?\*/", lambda comment: "\n" * comment[0].count("\n"), path.read_text(encoding="utf-8"), flags=re.S | re.M)
        for number, line in enumerate(text.split("\n"), 1):
            if line.strip() and not ENTRY.fullmatch(line.rstrip()):
                yield f'{path.relative_to(ROOT)}:{number}: a line is "English text" = "translation"; with \\" for a quote inside'


def codes():
    current = {old: code for code, old in OLD_CODES.items()}
    found = {path.parent.name[len("values-"):].replace("-r", "-") for path in RES.glob("values-*/strings.xml")}
    found = {current.get(code, code) for code in found}
    found |= {path.parent.stem for path in MAC.glob("*.lproj/Localizable.strings")}
    return sorted(found - {"en"}, key=lambda code: NAMES.get(code, code))


def percent(base, texts):
    # Rounded down: 100% means finished.
    return 100 * (len(base) - len(untranslated(base, texts))) // len(base)


def chart(rows):
    """One bar per language, for the README; it follows the reader's light or dark theme."""
    width, line, left, bar = 560, 30, 170, 320
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{len(rows) * line + 8}" role="img" '
           f'aria-label="{escape(", ".join(f"{name} {share}%" for name, share in rows))}">',
           "<style>text{font:14px -apple-system,'Segoe UI',Roboto,sans-serif;fill:#1f2328}.track{fill:#d1d9e0}"
           ".bar{fill:#1a7f37}@media(prefers-color-scheme:dark){text{fill:#f0f6fc}.track{fill:#3d444d}.bar{fill:#3fb950}}</style>"]
    for index, (name, share) in enumerate(rows):
        y = index * line + 4
        out += [f'<text x="0" y="{y + 19}">{escape(name)}</text>',
                f'<rect class="track" x="{left}" y="{y + 10}" width="{bar}" height="8" rx="4"/>',
                f'<rect class="bar" x="{left}" y="{y + 10}" width="{max(bar * share / 100, 8):g}" height="8" rx="4"/>',
                f'<text x="{left + bar + 14}" y="{y + 19}">{share}%</text>']
    return "\n".join(out + ["</svg>", ""])


def add(code):
    if code not in NAMES:
        sys.exit(f"{code}: not in NAMES in {pathlib.Path(__file__).name}. Add its code and its own name there first.")
    if code in codes() or code == "en":
        sys.exit(f"{code} is already there. See what is left: scripts/translations.py check {code}")
    source = (android_dir("en") / "strings.xml").read_text(encoding="utf-8")
    source = re.sub(r'\n[^\n]*translatable="false"[^\n]*', "", source)
    source = re.sub(r"<!--.*?-->\n", "", source, count=1, flags=re.S)      # about the English file
    # The plural forms this language has, each with the English text for many.
    source = re.sub(r'( *)<item quantity="one">.*?</item>\s*<item quantity="other">(.*?)</item>', lambda item: "\n".join(
        f'{item[1]}<item quantity="{form}">{item[2]}</item>' for form in forms(code)), source, flags=re.S)
    folder = android_dir(code)
    folder.mkdir()
    (folder / "strings.xml").write_text(re.sub(r"(<resources[^>]*>)", rf"\1\n    <!-- {TODO} -->", source, count=1), encoding="utf-8")
    folder = MAC / f"{code}.lproj"
    folder.mkdir()
    english = (MAC / "en.lproj/Localizable.strings").read_text(encoding="utf-8")
    (folder / "Localizable.strings").write_text(f"/* {TODO} */\n" + english[english.index("\n") + 1:], encoding="utf-8")
    (folder / "AppShortcuts.strings").write_text(
        f"/* {TODO} */\n" + (MAC / "en.lproj/AppShortcuts.strings").read_text(encoding="utf-8"), encoding="utf-8")
    (folder / "InfoPlist.strings").write_text(
        f"/* {TODO} */\n/* What macOS shows when it asks for a permission. */\n\n"
        + "".join(f'"{key}" = "{text}";\n' for key, text in permissions().items()), encoding="utf-8")
    # The Mac's code has its own text for one file, so only a language with more forms needs this.
    if set(forms(code)) - {"one", "other"}:
        (folder / "Localizable.stringsdict").write_bytes(plistlib.dumps({
            key: {"NSStringLocalizedFormatKey": "%#@count@",
                  "count": {"NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld",
                            **dict.fromkeys(forms(code), key)}}
            for key in mac("en") if "%lld files" in key}, sort_keys=False))


def main(args):
    if args[:1] == ["add"] and len(args) == 2:
        add(args[1])
    elif args[:1] == ["check"] and len(args) == 2:
        if args[1] not in codes():
            sys.exit(f"{args[1]}: no such language yet. Start it: scripts/translations.py add {args[1]}")
        for name, read in (("Android", android), ("macOS", mac)):
            base = read("en")
            left = untranslated(base, read(args[1]))
            print(f"{name}: {len(left)} left to translate", *(key if key == base[key][0] else f"{key}: {base[key][0]}" for key in left), sep="\n  ")
        problems = sorted(wrong(args[1]))
        print(f"Wrong: {len(problems)}", *problems, sep="\n  ")
        return 1 if problems else 0
    elif args not in ([], ["--check"]):
        sys.exit(__doc__)
    check = args == ["--check"]

    english = {"Android": android("en"), "macOS": mac("en")}
    rows, table, problems = [("English", 100)], ["| Language | Android | macOS |", "| --- | --- | --- |", "| English | 100% | 100% |"], []
    for code in codes():
        texts = {"Android": android(code), "macOS": mac(code)}
        share = {name: percent(english[name], texts[name]) for name in english}
        both = percent({(name, key): value for name in english for key, value in english[name].items()},
                       {(name, key): value for name in texts for key, value in texts[name].items()})
        rows.append((NAMES.get(code, code), both))
        table.append(f"| {NAMES.get(code, code)} (`{code}`) | {share['Android']}% | {share['macOS']}% |")
        problems += sorted(wrong(code))
        print(f"{code}: Android {share['Android']}%, macOS {share['macOS']}%")

    guide = GUIDE.read_text(encoding="utf-8")
    new = {CHART: chart(rows), GUIDE: re.sub(r"(<!-- table -->\n).*?(<!-- /table -->)", lambda m: m[1] + "\n".join(table) + "\n" + m[2], guide, flags=re.S)}
    for path, text in new.items():
        if (path.read_text(encoding="utf-8") if path.exists() else "") == text:
            continue
        if check and os.environ.get("GITHUB_EVENT_NAME") == "pull_request":
            # Someone who translates on GitHub's own page cannot run this; whoever merges it does.
            print(f"::warning::{path.relative_to(ROOT)} is out of date: run scripts/translations.py")
        elif check:
            problems.append(f"{path.relative_to(ROOT)} is out of date: run scripts/translations.py")
        else:
            path.write_text(text, encoding="utf-8")
    print(*problems, sep="\n", end="\n" if problems else "")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
