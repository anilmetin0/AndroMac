# Releasing

`.github/workflows/build.yml` does everything described here. A maintainer keeps the changelogs
current and raises `VERSION` when a version is ready. The pipeline is the same on
every push and pull request; only a push to `main` publishes at the end.

## What every run does

1. `scripts/verify-crypto.sh`: the CryptoKit and JCE implementations produce identical vectors.
2. `scripts/verify-handshake.sh`: the real Swift responder and Kotlin initiator complete a
   session over loopback.
3. `swift test` and `./gradlew :vectors:test`: the unit tests on both sides.
4. `./gradlew :app:lintDebug`: Android lint.
5. `macos/scripts/update-strings.sh --check` and `scripts/translations.py --check`: English and
   Turkish are complete, placeholders match, and the percentages are up to date.
6. `brew style Casks/*.rb`, the cask's version equals `VERSION`, and its checksum is
   `:no_check` until `v<VERSION>` exists.
7. The macOS bundle and the Android APK are built and uploaded as workflow artifacts.
8. `actionlint` checks the workflows, with shellcheck on every `run:` block, and `shellcheck`
   checks every shell script; both at warning level. `.github/actionlint.yaml` names the runner
   labels newer than actionlint's own list. A release waits for this job too.

A pull request, or a push to any other branch, stops there. A push to `main` continues to the
release job, on one of two channels.

## Two channels

| | Stable | Nightly |
|---|---|---|
| When | The first push to `main` after `VERSION` changes, a push whose commit message contains `[stable]`, or a manual run with channel `stable` | Every other push to `main` |
| Tag | `v<VERSION>` | `nightly`, moved to every new build |
| Title | `AndroMac <VERSION>` | `AndroMac nightly <YYYY-MM-DD> (<sha>)` |
| Marked | Latest | Pre-release, never latest |
| Assets | `AndroMac-<VERSION>-macOS.dmg`, `AndroMac-<VERSION>-macOS-arm64.dmg`, `AndroMac-<VERSION>-android.apk`, `SHA256SUMS.txt` | The same four, with `nightly` for the version |
| Notes | The `## <VERSION>` section of `CHANGELOG.md`, then the features and fixes since the previous version's tag | The features and fixes since `v<VERSION>` |
| Kept | Forever | Only the newest; a stable release refreshes it with its own build |

Ordinary pushes never rebuild a stable release. A manual run with channel `stable`, or a push
whose commit message contains `[stable]`, re-publishes it from that commit and moves the
`v<VERSION>` tag there.

A stable release is published as Latest right away: the nightly builds are where a version is
tested, so raising `VERSION` is the decision to ship it. `/releases/latest`, Obtainium's default
settings, the Homebrew cask and the apps' stable channel all see it at once. The apps with
**Nightly builds** on (Settings → Updates) follow every push.

There is one nightly release, re-created on every push, and its file names never change, so
the `andromac@nightly` cask has a single URL. A stable release refreshes it with the same build
under the nightly names: the nightly is always the newest build there is. The cask declares no
version (`version :latest`); the app it installs follows the nightly channel and updates itself.

A nightly is built after its version, so its title has none (`AndroMac nightly 2026-09-25
(abc1234)`); the apps read the version it builds on from the hidden last line. Apps before 1.2.0
read the version from the title only, so they see the stable releases but not these nightlies.

The notes are in English, with the same section of `CHANGELOG.tr.md` folded under them; an app in
Turkish shows that one. Both sections must exist, or the release fails. The commit list has New (`feat`) and Fixed (`fix`), with the scope shown as the platform
(`fix(macos):` becomes **Mac:**); docs, CI and other housekeeping commits are left out.

Every release body ends with the install line, which carries the build and the commit in an
HTML comment the release page does not show: `<!-- Build <N> · commit <sha> · version <VERSION> -->`.
The apps read the build number from it, and a nightly's version. The build number is the
workflow run number plus 100, which is also the Android `versionCode`, so a newer build always installs
over an older one. Inside the apps the version reads `<VERSION> (build · commit)`; a nightly after
1.2.0 reads `nightly 67 (abc1234)` in the update offer. Local builds show build 1, commit `local`.

A stable release fails, and publishes nothing, if `CHANGELOG.md` lacks a `## <VERSION>`
section. The header may carry a date (`## 1.2.0 - 2026-10-01`); only the version is matched.

## Releasing a version

1. Pick the version. Patch for fixes, minor for features, major for a protocol break that makes
   old and new builds refuse each other.
2. Rename `## Unreleased` to `## <version> - <date>` in `CHANGELOG.md` and `CHANGELOG.tr.md`.
3. Write the version into `VERSION` (one line, no `v`) and into `Casks/andromac.rb`, and set the
   cask's `sha256` to `:no_check`.
4. Commit as `chore(release): <version>` and push to `main`. That push publishes the stable
   release as Latest; the pushes after it publish nightly builds until the next version.
5. Watch the run with `gh run watch`, then check the release page.
6. Run `scripts/pin-cask.sh`, commit as `chore(cask): pin the <version> checksum` and push to
   `main`.

To rebuild a stable release in place, for example after a broken asset, put `[stable]` in the
commit message of the push, or run the workflow on `main` from the Actions tab with channel
`stable`. The DMG changes with it, so run step 6 again.

## Homebrew and Obtainium

- `Casks/andromac.rb` carries the version and downloads
  `releases/download/v<VERSION>/AndroMac-<VERSION>-macOS.dmg`. It changes with `VERSION`,
  and CI fails when the two disagree. Its `sha256` is `:no_check` until `v<VERSION>` is
  published, and CI fails when a new version carries a pinned one. `scripts/pin-cask.sh` then
  pins the checksum from the release's `SHA256SUMS.txt`, after checking it against the DMG the
  release serves. Until the checksum is pinned, the cask installs unverified, so run it right after
  the release. `andromac@nightly` stays `:no_check`: its DMG changes on every push under one URL. The cask declares `auto_updates true`: the
  app updates itself, through `brew upgrade` when Homebrew installed it.
- Obtainium keys on the tag name, which changes once per version, so it sees each stable release
  without extra options. The nightly release keeps one tag, so Obtainium may not notice a new
  nightly; the app's own **Nightly builds** setting follows them.

## Signing

- Android: the APK is signed with the two keystores in the `ANDROID_*` repository secrets, created
  by `scripts/setup-android-signing.sh`. `scripts/sign-apk.sh` puts both signatures on it, in a
  job of its own that runs no Gradle, so no build dependency ever sees the keys. Without
  the secrets the APK is signed with a debug key
  that changes every run, and Android refuses to upgrade an installation signed with a
  different key.
- macOS: every release has two images of the same app.
  - `AndroMac-<VERSION>-macOS.dmg` is signed with the Developer ID and notarized by Apple. The
    website, the casks and the updater since 2.0 take this one. Only this build puts the phone
    app's icon on a notification and keeps its key in the keychain that never asks. It needs the
    `DEVELOPER_ID_*` and `NOTARY_*` secrets, set by `scripts/setup-notarization.sh` (`--check`
    only tests the files). A refused notarization stops the release, with Apple's log in the run.
  - `AndroMac-<VERSION>-macOS-arm64.dmg` is signed with the self-signed certificate of the
    `MACOS_SIGNING_*` secrets (`scripts/setup-macos-signing.sh`). The updater up to 1.12.0 takes
    only this name and this signature; the copy it installs moves to the other image with the next
    update.

  With neither certificate, as in a fork, the build is signed ad-hoc. To make the notarized image
  by hand, run `macos/build.sh` and `macos/scripts/make-dmg.sh` with the variables they name. The
  Developer ID certificate, the profile and the App Store Connect key are renewed in the Apple
  Developer account; run the setup script again afterwards.

The setup scripts keep their keys and passwords in `~/.andromac/` on the machine that ran them and
never in the repository. Back that directory up: a lost Android key closes the upgrade path, and
a new Mac certificate means one more Keychain prompt for every user.

### Repository secrets

`gh secret list` shows the names and when each was set, never the values. The workflow uses these:

| Secret | What it is | Set by |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` | the APK key from before 2.0 | `scripts/setup-android-signing.sh` |
| `ANDROID_PLAY_KEYSTORE_BASE64`, `ANDROID_PLAY_KEYSTORE_PASSWORD` | the APK key shared with Google Play | `scripts/setup-android-signing.sh` |
| `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_PASSWORD`, `DEVELOPER_ID_PROFILE_BASE64` | the Developer ID certificate and its profile | `scripts/setup-notarization.sh` |
| `NOTARY_KEY_BASE64`, `NOTARY_KEY_ID` | the App Store Connect key for notarization | `scripts/setup-notarization.sh` |
| `MACOS_SIGNING_P12_BASE64`, `MACOS_SIGNING_PASSWORD` | the self-signed certificate for the older updater | `scripts/setup-macos-signing.sh` |

`GITHUB_TOKEN` comes with each run. A pull request from a fork sees none of the table.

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
rules forbid (the list above). From Android 14 on, a copy that has updated itself from GitHub makes
Android ask before another store replaces it.

Remote access needs iroh's 5 MB library, which only the arm64 build carries. On the few phones with a
32-bit processor, and on Chromebooks, the rest of AndroMac works.

## If something goes wrong

- If the release job failed: a stable re-publish deletes the old release before creating the new
  one, so a failure after that point leaves no release for the version until the next
  successful run. Fix the cause, then re-run the workflow.
- If the changelog section is missing, the stable job stops before touching the release; add the
  section and run it again.
- If the notes are wrong, edit the release on GitHub, or fix the changelog and re-publish.

## Dependencies

Dependabot opens weekly pull requests for the workflow actions and the Gradle setup.
`.github/workflows/dependabot.yml` merges one as soon as the build has passed on its head commit.
`.github/workflows/scrcpy.yml` checks every Tuesday for a new scrcpy release, which also brings
its adb, and opens a pull request that bundles it. `scripts/bump-scrcpy.sh` does the same by hand:
it updates the pinned version and hash in `macos/scripts/fetch-scrcpy.sh` and the versions in
`THIRD-PARTY-NOTICES.md`. Merging either is a push to `main`, so the nightly carries it; a stable
release with it still takes a raised `VERSION`.

`.github/workflows/updates.yml` follows the two that Dependabot cannot. Every Tuesday it looks for a new
release of each and opens a pull request:

| | What the pull request changes | By hand |
|---|---|---|
| scrcpy, with its adb | the pinned version and hash in `macos/scripts/fetch-scrcpy.sh`, the versions in `licenses/THIRD-PARTY-NOTICES.md` | `scripts/bump-scrcpy.sh` |
| iroh, in both apps at once | the library, checksum and Swift file on the Mac, `iroh-android` on the phone, the license texts | `scripts/bump-iroh.sh` |

GitHub runs no checks on a pull request that a workflow opened. Close and reopen it to start them. For
iroh do that before you merge, as a new version can change its functions. Only iroh's latest minor version
gets security fixes.

Merging any of these is a push to `main`, so the nightly carries it; a stable release with it still takes
a raised `VERSION`.

`main` refuses force-pushes and deletion (repository ruleset). Pull requests merge by squash only.
