# Releasing

`.github/workflows/build.yml` does everything described here. A maintainer keeps the changelogs
current, raises `VERSION` when a version is ready and starts the run that publishes it. The checks and
builds are the same on every push to `main` and pull request; only a run started for it publishes at the end.

## What every run does

1. `scripts/verify-crypto.sh`: the CryptoKit and JCE implementations produce identical vectors.
2. `scripts/verify-handshake.sh`: the real Swift responder and Kotlin initiator complete a
   session over loopback.
3. `swift test` and `./gradlew :vectors:test`: the unit tests on both sides.
4. `./gradlew :app:lintDebug`: Android lint.
5. `macos/scripts/update-strings.sh --check` and `scripts/translations.py --check`: English and
   Turkish are complete, placeholders match, and the percentages are up to date.
6. `brew style Casks/*.rb`, and the cask names a version that is released, with its checksum.
7. The macOS bundle and the Android APK are built and uploaded as workflow artifacts.
8. `actionlint` checks the workflows, with shellcheck on every `run:` block, and `shellcheck`
   checks every shell script; both at warning level. `.github/actionlint.yaml` names the runner
   labels newer than actionlint's own list. `gitleaks` looks for passwords and keys in every file; a
   line it is wrong about ends in `gitleaks:allow`. A release waits for this job too.
9. `zizmor` looks for security mistakes in the workflows when one changes, and once a week. Its version is
   the `ZIZMOR` line in `.github/workflows/codeql.yml`, raised by hand. `.github/zizmor.yml` names what is
   there on purpose.

A push, to `main` too, and a pull request stop there. A Dependabot branch is built once, by its
pull request.

## Publishing

Nothing is published until a maintainer starts a run on `main` for one of two channels, from a terminal or
with **Run workflow** on the Actions tab:

```bash
gh workflow run build.yml -f channel=stable    # or channel=beta; without a channel it only checks
```

It runs every check above on the newest commit of `main`, then publishes on GitHub and Google Play. Later
pushes neither stop it nor get into it. Two runs that publish take turns; a third one replaces the one that waits.

| | Stable | Beta |
|---|---|---|
| Started with | `channel=stable` | `channel=beta` |
| Tag | `v<VERSION>` | `beta`, moved to every new beta |
| Title | `AndroMac <VERSION>` | `AndroMac <VERSION> Beta <build>` |
| Marked | Latest | Pre-release, never latest |
| Assets | `AndroMac-<VERSION>-macOS-arm64.dmg`, `AndroMac-<VERSION>-android.apk`, `SHA256SUMS.txt` | The same three, with `beta` for the version |
| Notes | The downloads, the `## <VERSION>` section of both changelogs, then every feature and fix since the previous version, folded | The downloads, then every feature and fix since `v<VERSION>` |
| Kept | Forever | Only the newest |

A stable run stops if `v<VERSION>` is already out, so a `VERSION` nobody raised never replaces a release.
With `-f replace=true` it does: the release is published again from the newest commit of `main`, and the
`v<VERSION>` tag moves there.

A stable release is published as Latest right away: the beta versions are where a version is
tested. `/releases/latest`, Obtainium's default settings, the Homebrew cask and the apps' stable
channel all see it at once. The apps with **Beta versions** on (Settings → Updates) follow the betas too.

There is one beta release, re-created for every beta, and its file names never change, so
the `andromac@beta` cask has a single URL. A stable release leaves the beta as the last actual beta. The cask declares no
version (`version :latest`); the app it installs follows the beta channel and updates itself.

Up to 1.12.0 these builds were called nightly (`nightly`, `andromac@nightly`). The old apps find a prerelease
by its flag and its file endings, and `cask_renames.json` moves the old cask, so both follow the betas.

The notes are in English, with the same section of `CHANGELOG.tr.md` folded under them; an app in
Turkish shows that one. Both sections must exist, or the release fails. The downloads are one line of
links because the apps show the notes too, and those up to 1.12.0 leave out only lines that start with
`**Install:**` or `<sub>`: a table would show up in their update window. Below them comes
one list of commit subjects, features (`feat`) and fixes (`fix`, `perf`), newest first, each with its commit;
a merged pull request brings its number. A beta has that list alone. Docs, CI and other housekeeping
commits are left out.

Every release body ends with a line that carries the build and the commit in an
HTML comment the release page does not show: `<!-- Build <N> · commit <sha> · version <VERSION> -->`.
The apps read the build number from it, and a beta's version. The build number is the
workflow run number plus 250, which is also the Android `versionCode`, so a newer build always installs
over an older one. Inside the apps the version reads `<VERSION> (build · commit)`; a beta of
1.2.0 reads `beta 67 (abc1234)` in the update offer. Local builds show build 1, commit `local`.

A stable release fails, and publishes nothing, if either changelog lacks a `## <VERSION>`
section. The header may carry a date (`## 1.2.0 - 2026-10-01`); only the version is matched.

## Releasing a version

1. Pick the version. Patch for fixes, minor for features, major for a new generation of the
   apps, or a protocol break that makes old and new builds refuse each other.
2. Rename `## Unreleased` to `## <version>` in `CHANGELOG.md` and `CHANGELOG.tr.md`, and open
   each section with a short paragraph. It is also the version's text on Google Play, so it takes at most
   500 characters; `scripts/play.py check` tells, and CI fails without it.
3. Write the version into `VERSION` (one line, no `v`).
4. Commit as `chore(release): <version>` and push to `main`. That publishes nothing yet.
5. For a version with new features, `gh workflow run build.yml -f channel=beta` first: it comes out as
   "`<version>` Beta `<build>`" for phones and Macs with **Beta versions** on, as often as it takes. A beta
   named after a version that is already out stops the run.
   When it is good, add the date to both headings (`## <version> - <date>`), push, and start the run with
   `channel=stable`, which publishes the release as Latest.
6. Watch the run with `gh run watch`, then check the release page.
7. Run `scripts/pin-cask.sh`, commit as `chore(cask): <version>` and push to `main`. Until then Homebrew
   installs the version before.
8. Send the [Mac App Store](#mac-app-store) edition, which that run leaves out.

To rebuild a stable release in place, for example after a broken asset, add `-f replace=true` to step 5.
The DMG changes with it, so run step 7 again.

## Homebrew and Obtainium

- `Casks/andromac.rb` carries the version and downloads
  `releases/download/v<VERSION>/AndroMac-<VERSION>-macOS-arm64.dmg`. `scripts/pin-cask.sh` moves it to a
  version that is out, with the checksum from the release's `SHA256SUMS.txt`, after checking it against
  the DMG the release serves. So it never names a file that is not there, and never installs one
  unverified; CI fails otherwise. `andromac@beta` stays `:no_check`: its DMG changes with every beta under one URL. The cask declares `auto_updates true`: the
  app updates itself, through `brew upgrade` when Homebrew installed it.
- Obtainium keys on the tag name, which changes once per version, so it sees each stable release
  without extra options. The beta release keeps one tag, so for betas turn on **Include prereleases** and
  **Use release title as version string** there, or use the app's own **Beta versions** setting.

## Signing

- Android: the APK is signed with the two keystores in the `ANDROID_*` secrets, created
  by `scripts/setup-android-signing.sh`. `scripts/sign-apk.sh` puts both signatures on it, in a
  job of its own that runs no Gradle, so no build dependency ever sees the keys. Without
  the secrets the APK is signed with a debug key
  that changes every run, and Android refuses to upgrade an installation signed with a
  different key.
- macOS: `AndroMac-<VERSION>-macOS-arm64.dmg` is signed with the Developer ID and notarized by Apple. It needs
  the `DEVELOPER_ID_*` and `NOTARY_*` secrets, set by `scripts/setup-notarization.sh` (`--check` only tests
  the files). A refused notarization stops the release, with Apple's log in the run.

  Up to 1.12.0 the image used the same name but was signed with a self-signed certificate, and the
  updater of those versions installs nothing else. It opens the release page instead, so their users
  download 2.0.0 once by hand or with Homebrew.

  Without the certificate, as in a fork, the build is signed ad-hoc. To make the notarized image
  by hand, run `macos/build.sh` and `macos/scripts/make-dmg.sh` with the variables they name. The
  Developer ID certificate, the profile and the App Store Connect key are renewed in the Apple
  Developer account; run the setup script again afterwards.

The setup scripts keep their keys and passwords in `~/.andromac/` on the machine that ran them and
never in the repository. Back that directory up: a lost Android key closes the upgrade path, and
a new Mac certificate means one more Keychain prompt for every user.

### The `release` environment

The keys are secrets of a GitHub environment, not of the repository. Only a job on `main` gets them, and
only after the owner has approved it: a published build asks up to three times, under **Review deployments**
on the run's page. That way neither an app with write access nor a changed workflow can read them. Set it up
once, before the setup scripts:

```sh
ENVIRONMENT=repos/anilmetin0/AndroMac/environments/release
gh api -X PUT "$ENVIRONMENT" --input - <<JSON
{"can_admins_bypass": false,
 "reviewers": [{"type": "User", "id": $(gh api user --jq .id)}],
 "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
gh api -X POST "$ENVIRONMENT/deployment-branch-policies" -f name=main
```

`gh secret list --env release` shows the names and when each was set, never the values. The workflow uses these:

| Secret | What it is | Set by |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` | the APK key from before 2.0 | `scripts/setup-android-signing.sh` |
| `ANDROID_PLAY_KEYSTORE_BASE64`, `ANDROID_PLAY_KEYSTORE_PASSWORD` | the APK key shared with Google Play | `scripts/setup-android-signing.sh` |
| `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_PASSWORD`, `DEVELOPER_ID_PROFILE_BASE64` | the Developer ID certificate and its profile | `scripts/setup-notarization.sh` |
| `NOTARY_KEY_BASE64`, `NOTARY_KEY_ID` | the App Store Connect key for notarization | `scripts/setup-notarization.sh` |

`GITHUB_TOKEN` comes with each run. A pull request from a fork sees none of the table.

Only GitHub's own actions and the three others the workflows use may run. A workflow that needs a new one
fails until it is added under **Settings → Actions → General**.

## Google Play

`./gradlew :app:bundleRelease -Pplay` with the release's `-Pandromac…` values writes
`android/app/build/outputs/bundle/release/app-release.aab`. That build differs from the APK on
GitHub in what Play's rules forbid (`android/app/src/play/AndroidManifest.xml`):

- it does not update itself, and its Updates row opens the Play page;
- it has no automatic copy from the phone (the accessibility service and the overlay). The Quick
  Settings tile, Share and the Mac's panel still send the clipboard;
- it does not read SMS, contacts or the call log, so the Mac has no Messages page for that phone and
  the Calls page has the keypad without the two lists. Google reviews those permissions separately,
  which can take weeks; they can come back in an update of their own;
- before notification access it says what is read and where it goes.

`./gradlew :app:processReleaseManifest -Pplay` shows the merged result; a debug build does not remove the permissions.

Play Console asks for one declaration, the `connectedDevice` foreground service. Under Data safety, what is
synced needs no entry: it goes end-to-end encrypted to the user's own Mac. "Device or other IDs" is
declared as collected and shared, optional, for app functionality, because iroh's servers get the phone's iroh key
while remote access is on (PROTOCOL §7). A reviewer has no
Mac, so add a video of the two apps working together.

GitHub and Play share one identity. Play takes an app signing key of one's own only as RSA, and
the key of 1.x is EC, so since 2.0 the APK on GitHub carries both keys and the proof that the first
handed over to the second (`scripts/sign-apk.sh`). Play gets the second one,
`~/.andromac/play.keystore`, as the app signing key: choose "use my own key" when the app is
created, before the first upload. Both keys are needed for as long as AndroMac is released, and the
handover cannot be taken back.

| From | To | What Android does |
|---|---|---|
| GitHub 1.x | GitHub 2.0 | updates it, the pairing stays |
| Google Play | a newer GitHub build | updates it, the pairing stays |
| GitHub | a newer Google Play build | updates it, the pairing stays |
| either | an older build | refuses it |

Both take their build number from the same count, so it is one app with one key and one set of data, and
the newer build wins whichever store it comes from. Going from GitHub to Google Play gives up what Play's
rules forbid (the list above). Android does not ask before that: only the store that installed an app
first can claim its updates, not an app that updates itself.

Remote access needs iroh's 5 MB library, which only the arm64 build carries. On the few phones with a
32-bit processor, and on Chromebooks, the rest of AndroMac works.

### How a build gets there

`build.yml` sends every published build to Google Play after the GitHub release is out, with the same
version, build number and key:

| Build | Track | Text |
|---|---|---|
| stable | the closed test (`alpha`) now; production once `PLAY_STABLE_TRACK` says so | the opening paragraph of the version's section in both changelogs |
| beta | the closed test (`alpha`) now; the open test once `PLAY_BETA_TRACK` says so | "Test build of `<VERSION>`" and the same paragraph |

`play-bundle` builds the bundle without any key. `play` signs it (`scripts/sign-aab.sh`), asks Google for
a token that lasts 15 minutes and publishes (`scripts/play.py`). Google's answer is in the run's summary.
A refusal does not fail the run or touch the GitHub release. `.github/scripts/test-play.py` runs the script
against a local stand-in that takes only what Google's API description allows.

- **A review is under way.** A stable release cancels it and starts over with the newer build. A beta
  stops and leaves it alone; the next one tries again.
- **Google Play still counts the app as a draft.** The release is saved as a draft: roll it out in Play Console.
- **An earlier change was rejected.** The release is saved but not sent: press **Send for review** under
  Publishing overview in Play Console. Betas stop until then.
- **Uploading by hand** uses up the build number. A number above the workflow's own blocks every build up to
  it, so take the bundle from the run (`play-debug-key`, signed with `scripts/sign-aab.sh`).

When Google grants production access, give the service account the production permission in Play Console and
run `gh variable set PLAY_STABLE_TRACK --body production` and `gh variable set PLAY_BETA_TRACK --body beta`.
Google opens both tracks only after the closed test, so until then both kinds of build go there.

### Setting it up once

No Google key is stored on GitHub: Google trusts GitHub's word that the run belongs to this repository's
`main` and to a job in its `release` environment (Workload Identity Federation). Until `PLAY_SERVICE_ACCOUNT` is set, both jobs are skipped.

```sh
PROJECT=<project id>    # an own Google Cloud project; `gcloud projects create <id>` makes one
REPO_ID="$(gh api repos/anilmetin0/AndroMac --jq .id)"
ACCOUNT="play-publisher@$PROJECT.iam.gserviceaccount.com"

gcloud services enable androidpublisher.googleapis.com iam.googleapis.com \
  iamcredentials.googleapis.com sts.googleapis.com --project "$PROJECT"
gcloud iam service-accounts create play-publisher --project "$PROJECT"
gcloud iam workload-identity-pools create github --project "$PROJECT" --location global
gcloud iam workload-identity-pools providers create-oidc andromac --project "$PROJECT" \
  --location global --workload-identity-pool github \
  --issuer-uri https://token.actions.githubusercontent.com \
  --attribute-mapping "google.subject=assertion.sub,attribute.repository_id=assertion.repository_id,attribute.ref=assertion.ref" \
  --attribute-condition "assertion.repository_id == '$REPO_ID' && assertion.ref == 'refs/heads/main' && assertion.environment == 'release'"
POOL="$(gcloud iam workload-identity-pools describe github --project "$PROJECT" --location global --format 'value(name)')"
gcloud iam service-accounts add-iam-policy-binding "$ACCOUNT" --project "$PROJECT" \
  --role roles/iam.workloadIdentityUser \
  --member "principalSet://iam.googleapis.com/$POOL/attribute.repository_id/$REPO_ID"

gh variable set PLAY_IDENTITY_PROVIDER --body "$POOL/providers/andromac"
gh variable set PLAY_SERVICE_ACCOUNT --body "$ACCOUNT"    # last: this one turns the jobs on
```

Before that last line, invite the service account's address in Play Console under **Users and permissions**,
for AndroMac only, with **View app information (read-only)** and **Release apps to testing tracks**. The
account needs no role in the Google Cloud project itself.

## Mac App Store

`ANDROMAC_APPSTORE=1` builds a second edition of the Mac app from the same sources. The App Store asks for the
sandbox and forbids updaters and apps that type or click for the user, so `Package.swift` leaves out the
phone's screen, sound and apps in windows, the trackpad and keyboard, Fill code, the updater, own-name
notifications and the Do Not Disturb shortcut. `Sources/AndroMac/AppStore` stands in for them, and
`#if APPSTORE` hides their buttons. Notifications, SMS, calls, clipboard, files, music, Live Activities and
the widget are the same.

```bash
ANDROMAC_APPSTORE=1 CODESIGN_IDENTITY=- macos/build.sh    # try it here: sandboxed, signed for this Mac only
macos/scripts/make-pkg.sh                                 # the package for App Store Connect
```

The first one writes `macos/build/appstore/AndroMac.app`. It has no widget data and asks for the Keychain,
because only a provisioning profile grants those. `make-pkg.sh` names the certificates and the profile it
needs. CI neither builds nor sends this edition: those certificates stay on the maintainer's Mac, and the
script builds the package there.

## If something goes wrong

- If the macOS job was cancelled without a single step, GitHub had no Mac for it within 15 minutes.
  `.github/workflows/retry.yml` starts it again up to three times, as long as the commit is still the
  newest on `main`. After that: `gh run rerun <run id> --failed`.
- If the release job failed: a stable re-publish deletes the old release before creating the new
  one, so a failure after that point leaves no release for the version until the next
  successful run. Fix the cause, then re-run the workflow.
- If the changelog section is missing, the stable job stops before touching the release; add the
  section and run it again.
- If the notes are wrong, edit the release on GitHub, or fix the changelog and re-publish.

## Dependencies

Dependabot opens weekly pull requests: one for the workflow actions, one for the minor and patch updates of
the Android build, and one for each major version. None is merged without
you. Read the release notes, then:

- **A minor or patch update of the Android build:** approve it (`gh pr review <number> --approve`).
  `.github/workflows/dependabot.yml` merges it within three hours if every check passed. A new commit in the
  pull request needs a new approval.
- **A major version, or an update of the workflow actions:** `gh pr merge <number> --squash`. The actions
  run in the jobs that hold the signing keys.

GitHub cannot read the APK's libraries from Gradle files, so `.github/workflows/dependencies.yml` sends it
the list whenever they change. A published vulnerability in one of them then raises an alert, and
Dependabot opens the pull request with the fixed version without waiting for the weekly round. For a
library that only came along with another one there is an alert but no pull request. iroh and scrcpy get
theirs from the workflow below, and a vulnerability in scrcpy or its adb raises no alert here.

`.github/workflows/updates.yml` follows the two that Dependabot cannot. Every Tuesday it looks for a new
release of each and opens a pull request:

| | What the pull request changes | By hand |
|---|---|---|
| scrcpy, with its adb (merged to `main`, it also goes into installed Mac apps by itself) | the pinned version and hash in `macos/scripts/fetch-scrcpy.sh`, the versions in `licenses/THIRD-PARTY-NOTICES.md` | `scripts/bump-scrcpy.sh` |
| iroh, in both apps at once | the library, checksum and Swift file on the Mac, `iroh-android` on the phone, the license texts | `scripts/bump-iroh.sh` |

The checks of a pull request that a workflow opened wait until you press **Approve workflows to run** on
its page. Do that before you merge; a new iroh version can change its functions. Only iroh's latest minor version
gets security fixes.

Merging any of these publishes nothing; the next beta or stable run carries it.

`main` refuses force-pushes and deletion (repository ruleset). Pull requests merge by squash only.

## A security fix

1. A report arrives as a private advisory (Security → Advisories). Answer there, and accept it or close it.
   For a vulnerability you found yourself, open a draft advisory in the same place.
2. Write the fix on your own machine, not on a pushed branch, which everybody can read. GitHub's private
   fork for the advisory runs no checks, so run `scripts/verify-crypto.sh`, `scripts/verify-handshake.sh`
   and the unit tests yourself.
3. Release it as a patch version with the steps above, the fix and `chore(release)` in one push and the
   stable run right after it: the fix is public from that push, and a beta alone does not reach most people.
4. When the release is out, name the fixed version in the advisory and publish it. Ask for a CVE there if
   other projects need to refer to it.

An alert for a library goes the same way from step 3 on, once its pull request is merged.
