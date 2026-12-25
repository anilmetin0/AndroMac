# Contributing

AndroMac is a small project with a narrow scope and a few fixed rules. This page covers reporting
a bug, suggesting a feature, and sending a change.

The repository language is English: code, comments, commit messages, issues and documentation.
Turkish exists as a translation, in `README.tr.md`, `docs/GUIDE.tr.md`, `CHANGELOG.tr.md` and
the app resources. The README is the short front page; detail belongs in `docs/GUIDE.md`, and each
English file and its Turkish twin keep the same structure. Issues and pull request descriptions
in Turkish are fine.

## Reporting a bug

1. On the Mac choose **Help → Report a Problem…**, on the phone **Settings → Report a problem**. If the
   two do not talk to each other, do it on both.
2. **Save the report.** It is a text file in Downloads with the versions, the missing permissions and
   AndroMac's own log. Names, addresses, links and file names are taken out, and it never holds
   message content or key material. Read it before you send it.
3. **Open the form on GitHub.** The versions are already filled in. The page is public and needs a free
   GitHub account.
4. Drop the file into **Report**, then write the steps that lead to the problem, what you expected and
   what happened instead.

From a build of your own you can also watch the logs, see [Build](#build).

Do not report a security vulnerability in an issue. Follow [SECURITY.md](SECURITY.md) instead.

## Suggesting a feature

Open an issue with the Feature request template. Before you do, check the [scope](#scope) and the
energy contract in [docs/ENERGY.md](docs/ENERGY.md): a feature that needs a periodic timer,
polling or a wakelock on the phone will not fit. To talk an idea through first, use
[Discussions](https://github.com/anilmetin0/AndroMac/discussions).

## Making a change

1. Fork the repository and create a branch from `main`.
2. Install the tools listed under [Toolchain](#toolchain).
3. Build both apps and run the unit tests as described under [Build](#build).
4. If you touch crypto, the handshake, framing or the message set, run
   `scripts/verify-crypto.sh` and `scripts/verify-handshake.sh`
   ([what they check](#the-two-verification-scripts)).
5. If you add or change a user-visible string, run `macos/scripts/update-strings.sh --check` and
   `scripts/translations.py` (see the string rule under [Rules](#rules)).
6. If users will notice the change, add an entry under `## Unreleased` in both `CHANGELOG.md` and
   `CHANGELOG.tr.md`.
7. Write commit messages as [Conventional Commits](https://www.conventionalcommits.org): `feat:`,
   `fix:`, `docs:`, `ci:`, `build:`, `refactor:`, `perf:` or `chore:`, with an optional scope
   such as `fix(macos):`.
8. Open a pull request against `main` and fill in the template. CI must be green before it is
   merged.

After the merge, the push to `main` publishes a nightly build. A stable release is published only
when `VERSION` is raised; [docs/RELEASING.md](docs/RELEASING.md) describes the pipeline.

## Scope

AndroMac connects phones and Macs, on the local network or, once the user turns it on, from anywhere.
A phone talks to one Mac at a time and can switch between the Macs it knows.

Out of scope: MMS and RCS. Bluetooth call control uses macOS HFP and the
phone's system Bluetooth pairing. Call audio depends on whether macOS can open the SCO channel;
do not claim microphone or speaker support without testing both directions on hardware.

## Toolchain

| | Version |
|---|---|
| macOS | 14 Sonoma or later to run, and to build |
| Xcode | 27 or later, for the Swift 6.4 toolchain |
| JDK | 25 |
| Android SDK | platform 37.2 (Android 17), build-tools 37.0.0 |
| Gradle | 9.9.4, through the wrapper, downloaded automatically |
| Android Gradle Plugin | 9.5.3, with its built-in Kotlin |
| Kotlin | 2.5.0, for the plain-JVM `vectors` module only |
| Python 3 | for `macos/scripts/update-strings.sh`, `scripts/translations.py` and `scripts/bump-scrcpy.sh` |

The Android build targets Java 21 bytecode and `minSdk` 29, which is Android 10.

`JAVA_HOME` is used if it is set. Otherwise the scripts pick the newest JDK 25 that `java_home`
reports, and fall back to the default JDK, so a normal machine needs no setup.

## Build

```bash
scripts/verify-crypto.sh && scripts/verify-handshake.sh   # proof first

macos/scripts/fetch-scrcpy.sh                             # optional: bundle scrcpy and adb
macos/build.sh                                            # → macos/build/AndroMac.app
open -g -j macos/build/AndroMac.app

android/gradlew -p android :app:installDebug              # phone attached over adb
```

`android/gradlew -p android :app:assembleDebug` builds the APK without installing it.
`macos/build.sh debug` builds the unoptimized macOS binary.

Keep tests and screenshots headless. Skip the manual launch above. Run the built executable
with a temporary HOME, ANDROMAC_DEMO=1 and ANDROMAC_DEMO_OUTPUT pointing to a PNG.
It renders the panel offscreen and exits. Set ANDROMAC_DEMO_TAB=settings for the main view.
Never activate the app or order a test window onscreen.

Unit tests live next to the pure logic they cover and run without a device:

```bash
(cd macos && swift test)                                  # macos/Tests/AndroMacKitTests
android/gradlew -p android :vectors:test                  # android/vectors/src/test
```

Platform-free Kotlin (anything in `core/` or `feature/` that imports no `android.*` package) can be
added to the `vectors` source set in `android/vectors/build.gradle.kts` and tested there.

`build.sh` signs the bundle with the "AndroMac Self-Signed" certificate when your Keychain has
it, and ad-hoc otherwise. An ad-hoc signature is a different identity on every build, so the
Keychain asks for permission every time you launch. `scripts/setup-macos-signing.sh --local`
creates the certificate for local builds. `CODESIGN_IDENTITY` picks another one, and
`CODESIGN_IDENTITY=-` forces ad-hoc:

```bash
scripts/setup-macos-signing.sh --local
CODESIGN_IDENTITY="Apple Development: you@example.com" macos/build.sh
```

To watch a live connection:

```bash
adb logcat -s AndroMac
log stream --predicate 'senderImagePath CONTAINS "AndroMac"'
```

Neither log carries message content or key material, and it must stay that way.

## The two verification scripts

The crypto is implemented twice and independently: CryptoKit on macOS, JCE on Android. One byte
of disagreement, in the X9.62 encoding, the HKDF info string, the nonce layout or the GCM tag
position, breaks the handshake on device with no useful error. The two scripts prove that the
implementations agree.

| Script | What it proves |
|---|---|
| `scripts/verify-crypto.sh` | CryptoKit and JCE produce identical vectors: key encoding, HKDF, nonce layout, GCM tag position, SAS derivation. |
| `scripts/verify-handshake.sh` | The real `Session.accept` in Swift talks to the real `Session.connect` in Kotlin over loopback: frame order, the confirmation round, the pin check, the SAS matching on both sides, and 12 frames in counter order in each direction. |

Run both whenever you touch crypto, the handshake, framing or the message set. Passing one does
not imply the other. During development the vectors passed while the handshake failed, because
the `dh2` and `dh3` order was written the wrong way round on macOS. CI runs both on every push,
on every branch.

## Rules

Keep the energy contract. The rules in [docs/ENERGY.md](docs/ENERGY.md) are part of the
protocol. No periodic timer on the phone, no polling, no wakelock, and filtering on the phone
before anything is sent. Expensive work belongs on the Mac, which is on wall power. If a change
needs a new wakeup on the phone, say why in the pull request description.

No new third-party dependencies. The Mac app has only iroh. The Android app has iroh,
Bouncy Castle and Jetpack Compose with Material 3. Network framework,
CryptoKit, AppKit, UserNotifications, `NsdManager`, `javax.crypto` and `org.json` all ship with
the platforms. The one exception is the `vectors` module, which runs on a plain JVM where
`org.json` is not part of the runtime, so it declares that one dependency. Screen mirroring adds
no dependency either: the Mac package carries the scrcpy release as separate programs, started
as child processes, pinned by version and SHA-256 in `macos/scripts/fetch-scrcpy.sh`. To move
to a new scrcpy release, change `VERSION` and `SHA256` there together and update
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). Before adding anything, check what the platform
already gives you.

Keep the protocol document current. [docs/PROTOCOL.md](docs/PROTOCOL.md) describes the format
both sides are written against. If you change the wire format or the message set, update it in
the same pull request.

Never hardcode a user-visible string. On Android use resource ids, `@string/settings_language`
and `getString(R.string.…)`, and add the English text to `values/strings.xml` first. On macOS the
English literal is the key: `Text("Remove pairing")`, `String(localized: "Restart")`. After adding
a new one, run `macos/scripts/update-strings.sh` with no flag to regenerate the `.strings` files,
then fill in the Turkish it marked `TODO translate` and delete that comment.

Validate what arrives. A sender's limits do not protect the receiver. Every incoming field has
its own length check on the receiving side, and new message fields need one too.

## Translations

[docs/TRANSLATING.md](docs/TRANSLATING.md) shows how far each language is and how to add or improve
one. No code change is needed.

A text you add in English also needs its Turkish version, and CI fails without it. Other languages
may lag behind: their users see the English text until someone translates it. Run
`scripts/translations.py` afterwards, which updates the percentages.

## Pull requests

- Keep the change small, with one subject per pull request.
- In the template, say which devices and OS versions you tested on.
- Do not bump the `VERSION` file in a feature pull request. Raising it publishes a stable
  release, so it gets its own commit.
- Contributions are licensed under the project's license, GPL-3.0-or-later, with the
  additional terms in `NOTICE`. New Swift and Kotlin files start with the same license header.
- By opening a pull request you confirm the [Developer Certificate of Origin](https://developercertificate.org):
  you wrote the change, or have the right to submit it under this license. Name the source and the
  license of anything you copied.

## Releases and the Homebrew cask

[docs/RELEASING.md](docs/RELEASING.md) is the release checklist. To release, rename `## Unreleased`
in both changelogs to the version, set it in `VERSION` and `Casks/andromac.rb`, and push. CI fails
when the cask and `VERSION` disagree, and anything in `Casks/` must pass `brew style Casks/*.rb`.

## Repository layout

```
README.md, README.tr.md            the short front page
LICENSE                            GNU GPL v3, the license of everything from 2.0.0 on
CHANGELOG.md, CHANGELOG.tr.md      the changelog; the release job reads CHANGELOG.md
VERSION                            the released version; raising it publishes the next stable release
CODE_OF_CONDUCT.md                 how we treat each other, and where to report
NOTICE                             copyright and the additional terms under GPLv3 section 7
TRADEMARKS.md                      what the name and icon may be used for
SECURITY.md                        how to report a vulnerability
PRODUCT.md                         who AndroMac is for and how it should look and read
THIRD-PARTY-NOTICES.md             what the Mac package and the APK bundle, and the licenses
THIRD-PARTY-IROH.txt               the license texts of iroh's Rust crates; both apps carry it
Casks/andromac.rb                  Homebrew cask; its version follows VERSION, CI checks it
Casks/andromac@nightly.rb          the cask for the nightly release, with no version to follow

docs/
  GUIDE.md, GUIDE.tr.md            the user guide: install, pairing, features, settings, trust model
  PROTOCOL.md                      the wire protocol both sides are written against
  ENERGY.md                        the energy rules, where each lives, and how to measure them
  PERF.md                          performance measurements and how to repeat them
  RELEASING.md                     the release checklist and what the pipeline does with it
  TRANSLATING.md                   how to add or correct a language
  images/                          screenshots and the icon the READMEs show

scripts/
  verify-crypto.sh                 proves the two crypto implementations agree, vector by vector
  verify-handshake.sh              runs the real Swift and Kotlin session code over loopback
  setup-android-signing.sh         creates the APK signing key and uploads it as secrets
  setup-macos-signing.sh           creates the Mac's self-signed certificate and uploads it as
                                   secrets; --local only imports it for local builds
  setup-notarization.sh            uploads the Developer ID certificate and Apple's key as secrets
  sign-apk.sh                      signs the APK with the old and the current key
  pin-cask.sh                      pins the stable DMG's checksum in Casks/andromac.rb
  translations.py                  how much of each language is translated; starts a new one
  bump-scrcpy.sh                   moves the bundled scrcpy and adb to the latest release
  iroh-licenses.py                 writes THIRD-PARTY-IROH.txt

.github/
  workflows/build.yml              verify, test, build both apps, publish the release
  workflows/codeql.yml             CodeQL on the workflow files
  workflows/scrcpy.yml             weekly: opens a pull request when scrcpy has a new release
  workflows/pages.yml              publishes the website from the landing branch, with the newest
                                   stable downloads and its numbers
  workflows/dependabot.yml         merges a Dependabot pull request once every check passed
  scripts/                         the Python behind bump-scrcpy.sh, and the merge gate's tests
  dependabot.yml                   weekly updates for the actions and the Gradle plugins
  ISSUE_TEMPLATE/, PULL_REQUEST_TEMPLATE.md

android/                           minSdk 29; Compose, Material 3, iroh and Bouncy Castle
  app/src/main/kotlin/dev/andromac/
    core/                          platform-free: Crypto, Session, Protocol, Store, Link, Version,
                                   FileNames, NetworkInfo, MacPick, NotificationImage, Sms,
                                   ReconnectPolicy
    net/                           LinkService (connect loop, backoff, dispatch), Discovery (mDNS
                                   only while there is no connection), BootReceiver
    feature/                       one file per synced thing: NotificationRelay, ClipboardBridge,
                                   BatteryReporter, MediaBridge, SystemBridge, FileTransfer,
                                   FindPhone, LauncherApps, UpdateCheck, Updater, and their helpers
    ui/                            the activities and the Permissions model
  app/src/main/res/                values/ is English, the base language; values-tr/ is Turkish
  vectors/                         runs Crypto, Session and Protocol on a plain JVM for the scripts
    src/test/                      JVM unit tests

macos/                             Swift package, swift-tools 6.2, macOS 14+, iroh is the only dependency
  build.sh                         builds and packages the .app, sets the version, signs it
  scripts/fetch-scrcpy.sh          fetches and verifies the bundled scrcpy and adb into vendor/
  scripts/update-strings.sh        extracts the localization keys and rewrites the .strings files
  scripts/make-dmg.sh              packs the .app into the disk image
  scripts/measure-panel.py, measure-text.swift
                                   measure the panel's layout and the text code (docs/PERF.md)
  ShareExtension/                  Send to Android in Finder's Share menu
  BannerHelper/                    shows a phone app's notifications under that app's own name
  WidgetExtension/                 the battery widget; only in builds signed with a Developer ID
  Resources/                       Info.plist, en.lproj and tr.lproj, make-icon.swift
  Sources/AndroMacKit/             platform-free: Crypto, Session, Wire, Version, FileNames,
                                   PairedDevice, SealedFile, AdbOutput, ReleaseInfo,
                                   VerificationCode, NotificationAction, NotificationImage,
                                   NotificationHistoryEntry, SMS, WebLink, Scrcpy, PhoneApp
  Sources/AndroMac/                the app: Server (Bonjour, handshake limits, dispatch), AppState,
                                   Store, ScreenMirror, PhoneApps, FileTransfer, the updater and the SwiftUI views
  Sources/IrohLib/                 iroh's generated Swift file, unmodified
  Sources/SelfTest/                the vector printer and handshake responder the scripts use
  Tests/AndroMacKitTests/          Swift Testing unit tests
  Tests/Fixtures/                  recorded GitHub release JSON the update tests read
```
