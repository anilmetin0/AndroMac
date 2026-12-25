#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
"""Puts a published build on Google Play (docs/RELEASING.md, "Google Play").

    scripts/play.py check            the release texts for Play exist and fit; CI runs this on every push
    scripts/play.py notes            print the texts the build would get
    scripts/play.py publish <aab>    upload the bundle and release it

A stable release goes to PLAY_STABLE_TRACK ("alpha", the closed test, unless set) and to the internal
test, a nightly to the internal test alone. `publish` needs PLAY_TOKEN, an access token for the
androidpublisher scope, and VERSION, BUILD and CHANNEL as build.yml's version job gives them."""
import json, os, re, subprocess, sys, urllib.error, urllib.parse, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = "dev.andromac"
API = os.environ.get("PLAY_API", "https://androidpublisher.googleapis.com")
LIMIT = 500  # characters for each language, Play's own limit
LANGUAGES = {"en-US": ("CHANGELOG.md", "Test build after {}."),
             "tr-TR": ("CHANGELOG.tr.md", "{} sürümünden sonraki deneme sürümü.")}


class Refused(Exception):
    """What Play, or a check before it, said no with."""


def lead(file, version):
    """The first paragraph of a version's section as plain text, "" when a heading or list comes first."""
    section = re.search(rf"^## {re.escape(version)}\b[^\n]*\n(.*?)(?=^## |\Z)", (ROOT / file).read_text(), re.M | re.S)
    first = section.group(1).strip().split("\n\n")[0] if section else ""
    if re.match(r"#|[-*] ", first):
        return ""
    return re.sub(r"\[([^\]]+)\]\([^)]+\)|\*\*|`", r"\1", " ".join(first.split()))


def commits(previous):
    """The features and fixes since `previous` that reach the phone, newest first."""
    log = subprocess.run(["git", "log", "--no-merges", "--format=%s", f"{previous}..HEAD"],
                         cwd=ROOT, capture_output=True, text=True, check=True).stdout
    found = re.findall(r"^(?:feat|fix)(?:\(android\))?!?: (.+)$", log, re.M)
    return ["• " + s[0].upper() + s[1:] for s in found]


def notes(channel, version, previous=""):
    texts = {}
    for language, (file, head) in LANGUAGES.items():
        if channel == "stable":
            texts[language] = lead(file, version)
            continue
        text = head.format(version)
        # Commits are in English, so they are for that text only.
        lines = [lead(file, "Unreleased")] if lead(file, "Unreleased") else \
            commits(previous) if previous and language == "en-US" else []
        for line in lines:
            if len(text) + 1 + len(line) <= LIMIT:
                text += "\n" + line
        texts[language] = text
    return texts


def check():
    version = (ROOT / "VERSION").read_text().strip()
    wrong = []
    for language, (file, _) in LANGUAGES.items():
        text = lead(file, version)
        if not text:
            wrong.append(f"{file}: '## {version}' has to open with a short paragraph, Google Play's text for it")
        elif len(text) > LIMIT:
            wrong.append(f"{file}: the first paragraph of '## {version}' has {len(text)} characters, Google Play takes {LIMIT}")
    return wrong


def call(method, path, body=None, data=None, **query):
    url = f"{API}{'/upload' if data else ''}/androidpublisher/v3/applications/{PACKAGE}/edits{path}"
    if query:
        url += "?" + urllib.parse.urlencode(query)
    request = urllib.request.Request(url, method=method, data=data or (json.dumps(body).encode() if body is not None else None))
    request.add_header("Authorization", "Bearer " + os.environ["PLAY_TOKEN"])
    request.add_header("Content-Type", "application/octet-stream" if data else "application/json")
    try:
        with urllib.request.urlopen(request, timeout=300) as response:
            return json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        text = error.read().decode(errors="replace")
        try:
            text = json.loads(text)["error"]["message"]
        except (ValueError, KeyError, TypeError):
            text = text[:300]
        raise Refused(f"{text} (HTTP {error.code})") from None
    except OSError as error:
        raise Refused(f"no answer from Google Play: {error}") from None


def publish(bundle, channel, version, build, stable_track, texts):
    """Returns what happened, for the run's summary."""
    edit = call("POST", "", {})["id"]
    try:
        tracks = {t["track"]: t.get("releases", []) for t in call("GET", f"/{edit}/tracks").get("tracks", [])}
        # Google's guide calls the internal test "qa", its answers have long said "internal".
        internal = "qa" if "qa" in tracks else "internal"
        targets = [stable_track, internal] if channel == "stable" else [internal]
        missing = [t for t in targets if t not in tracks]
        if missing:
            raise Refused(f"there is no track {', '.join(missing)}, only {', '.join(sorted(tracks))}")
        newest = max((int(c) for r in tracks.values() for x in r for c in x.get("versionCodes", [])), default=0)
        if newest >= build:
            raise Refused(f"Google Play already has build {newest}, and this is {build}")

        uploaded = call("POST", f"/{edit}/bundles", data=Path(bundle).read_bytes(), uploadType="media")["versionCode"]
        if uploaded != build:
            raise Refused(f"the bundle is build {uploaded}, not {build}")

        release = {"name": f"{version} ({build})" if channel == "stable" else f"nightly {build}",
                   "versionCodes": [str(build)], "status": "completed",
                   "releaseNotes": [{"language": language, "text": text} for language, text in texts.items()]}
        # By default a commit cancels a review that is under way and starts it over. A newer release
        # may do that, a nightly may not.
        options = {} if channel == "stable" else {"changesInReviewBehavior": "ERROR_IF_IN_REVIEW"}
        while True:
            try:
                for track in targets:
                    call("PUT", f"/{edit}/tracks/{track}", {"track": track, "releases": [release]})
                call("POST", f"/{edit}:commit", **options)
                break
            except Refused as refusal:
                # An app that was never released takes drafts only.
                if "draft app" in str(refusal) and release["status"] != "draft":
                    release["status"] = "draft"
                # After a rejection Google wants a person to send the changes for review.
                elif "changesNotSentForReview to true" in str(refusal) and channel == "stable" \
                        and "changesNotSentForReview" not in options:
                    options["changesNotSentForReview"] = "true"
                else:
                    raise
    except Refused:
        try:
            call("DELETE", f"/{edit}")
        except Refused:
            pass  # it expires by itself
        raise
    done = f"{release['name']} is on {' and '.join(targets)}."
    if release["status"] == "draft":
        done += " As a draft, because Google Play still counts the app as one: open the release in Play Console and roll it out."
    if "changesNotSentForReview" in options:
        done += " Not sent for review, because an earlier change was rejected: press Send for review under Publishing overview in Play Console."
    return done


def main(arguments):
    if arguments == ["check"]:
        wrong = check()
        for line in wrong:
            print(f"::error::{line}")
        return 1 if wrong else 0
    env = os.environ
    channel, version = env["CHANNEL"], env["VERSION"]
    texts = notes(channel, version, env.get("PREVIOUS", ""))
    if arguments == ["notes"]:
        print("\n\n".join(f"{language}:\n{text}" for language, text in texts.items()))
        return 0
    if len(arguments) != 2 or arguments[0] != "publish":
        sys.exit(__doc__)
    try:
        answer, failed = publish(arguments[1], channel, version, int(env["BUILD"]),
                                 env.get("PLAY_STABLE_TRACK") or "alpha", texts), 0
        print(answer)
    except Refused as refusal:
        answer, failed = f"Not on Google Play: {refusal}", 1
        print("::warning title=Google Play::" + answer.replace("%", "%25").replace("\n", "%0A"))
    if summary := env.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a") as out:
            out.write(f"### Google Play\n\n{answer}\n")
    return failed


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
