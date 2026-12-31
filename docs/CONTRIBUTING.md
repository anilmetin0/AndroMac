# Contributing

AndroMac is a small project with a narrow scope and a few fixed rules. This page covers reporting
a bug, suggesting a feature, and sending a change. For a question, use
[Discussions](https://github.com/anilmetin0/AndroMac/discussions/categories/q-a).

The repository language is English: code, comments, commit messages, issues and documentation.
Turkish exists as a translation, in `README.tr.md`, `docs/GUIDE.tr.md`, `CHANGELOG.tr.md` and
the app resources. The README is the short front page; detail belongs in `docs/GUIDE.md`, and each
English file and its Turkish twin keep the same structure. Issues and pull request descriptions
in Turkish are fine.

## Reporting a bug

1. On the Mac choose **Help → Report a Problem…**, on the phone **Settings → Report a problem**. If the
   two do not talk to each other, do it on both. Otherwise the Mac's report holds the phone's part too.
2. **Save the report.** It is a text file in Downloads (`AndroMac-<version>-macOS-report-<date>.txt`) with the
   versions, the settings, the permissions, recent crashes and AndroMac's own log. The log survives a restart; each side keeps about
   the last 500 KB, on that device only. Names, addresses, links and file names are taken out, and it never holds
   message content or key material. Read it before you send it.
3. **Open the form on GitHub.** The versions are already filled in. The page is public and needs a free
   GitHub account.
4. Drop the file into **Report**, then write the steps that lead to the problem, what you expected and
   what happened instead.

From a build of your own you can also watch the logs, see [Build](#build).

Do not report a security vulnerability in an issue. Follow [SECURITY.md](SECURITY.md) instead.

In the code, `Journal.note` (Mac) and `Journal.i` / `Journal.w` (phone) write to that log. Log what happened and why it
failed, never a name, an address, a title or a text: the filter on the way out is a second line of defense.

## Suggesting a feature

Open an issue with the Feature request template. Before you do, check the [scope](#scope) and the
energy contract in [docs/ENERGY.md](ENERGY.md): a feature that needs a periodic timer,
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
8. Open a pull request against `main` and fill in the template. For a large change, open an issue first,
   so that nobody writes code that does not fit.

What happens next: CI builds and tests both apps, CodeRabbit leaves an automatic review, and the
maintainer reads the change and merges it once CI is green. The automatic review is advice: it can be
wrong, and nothing waits for it. The pull request becomes one commit with its
title as the message, so write the title as a Conventional Commit too. This is a spare-time project; if
you hear nothing for two weeks, leave a comment.

A merge publishes nothing. Your change reaches users with the next beta or stable release, which the
maintainer starts by hand; [docs/RELEASING.md](RELEASING.md) describes the pipeline.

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
| Python 3 | for `macos/scripts/update-strings.sh`, `scripts/translations.py` and the `scripts/bump-*.sh` scripts |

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

For a screenshot with made-up data, run the built executable with a temporary `HOME`, `ANDROMAC_DEMO=1`
and `ANDROMAC_DEMO_OUTPUT` set to a PNG path. It draws the panel without opening a window and exits.
`ANDROMAC_DEMO_TAB=settings` draws the window instead.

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
the `dh2` and `dh3` order was written the wrong way round on macOS. CI runs both on every
pull request and on `main`.

## Rules

Keep the energy contract. The rules in [docs/ENERGY.md](ENERGY.md) are part of the
protocol. No periodic timer on the phone, no polling, no wakelock, and filtering on the phone
before anything is sent. Expensive work belongs on the Mac, which is on wall power. If a change
needs a new wakeup on the phone, say why in the pull request description.

No new third-party dependencies. The Mac app has only iroh. The Android app has iroh,
Bouncy Castle and Jetpack Compose with Material 3. Network framework,
CryptoKit, AppKit, UserNotifications, `NsdManager`, `javax.crypto` and `org.json` all ship with
the platforms. The one exception is the `vectors` module, which runs on a plain JVM where
`org.json` is not part of the runtime, so it declares that one dependency. Screen mirroring adds
no dependency either: the Mac package carries the scrcpy release as separate programs, started
as child processes, pinned by version and SHA-256 in `macos/scripts/fetch-scrcpy.sh`. `scripts/bump-scrcpy.sh`
moves it to a new release, with the versions in
[THIRD-PARTY-NOTICES.md](../licenses/THIRD-PARTY-NOTICES.md). Before adding anything, check what the platform
already gives you.

Keep the protocol document current. [docs/PROTOCOL.md](PROTOCOL.md) describes the format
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

[docs/TRANSLATING.md](TRANSLATING.md) shows how far each language is and how to add or improve
one. No code change is needed.

A text you add in English also needs its Turkish version, and CI fails without it. Other languages
may lag behind: their users see the English text until someone translates it. If you remove a text or
change its placeholders, do the same in every language. Run `scripts/translations.py` afterwards, which
updates the percentages.

## Pull requests

- Keep the change small, with one subject per pull request.
- In the template, say which devices and OS versions you tested on.
- The maintainer's own changes go straight to `main`, after the checks above. Through a pull request, so that
  CI and a second look come first, go changes to the encryption, the pairing, the message format, the
  permissions, the updater, the signing and `.github/`.
- Do not bump the `VERSION` file in a feature pull request. It is raised for a release, in a
  commit of its own.
- Contributions are licensed under the project's license, GPL-3.0-or-later, with the
  additional terms in `NOTICE`. New Swift and Kotlin files start with the same license header.
- You keep the copyright to your change. By opening a pull request you also allow the maintainer, Anıl Metin,
  to distribute it as part of AndroMac through app stores, such as the Mac App Store and Google Play, under
  the terms those stores require. The source code stays available under the GPL.
- By opening a pull request you confirm the [Developer Certificate of Origin](https://developercertificate.org):
  you wrote the change, or have the right to submit it under this license. Name the source and the
  license of anything you copied.

## Releases and the Homebrew cask

Only the maintainer releases, with the checklist in [docs/RELEASING.md](RELEASING.md). The cask follows
after the release, through `scripts/pin-cask.sh`. Anything in `Casks/` must pass `brew style Casks/*.rb`.

## What fits AndroMac

- The connection, the battery, the last copy and the newest notification are readable without a click.
- Each app looks and behaves like its own system's apps. Custom drawing is for what the system has not got.
- Every permission and everything done in the background is explained where it is asked for.
- No notification, prompt or change of focus that the user did not cause.
- It works on Wi-Fi without internet, and with no account.

## Repository layout

```
README.md, README.tr.md            the short front page
CHANGELOG.md, CHANGELOG.tr.md      the changelog; the release job reads both
LICENSE, NOTICE                    GNU GPL v3 from 2.0.0 on, the copyright and the terms added under section 7
VERSION                            the version the next stable release gets
Casks/                             the Homebrew casks: andromac.rb the latest stable release, andromac@beta.rb the beta

docs/
  GUIDE.md, GUIDE.tr.md            the user guide: install, pairing, features, settings, trust model
  PROTOCOL.md                      the wire protocol both sides are written against
  SECURITY.md                      how to report a vulnerability, and what to know before you do
  ENERGY.md, PERF.md               the energy rules, the performance measurements and how to repeat them
  RELEASING.md                     the release checklist and what the pipeline does with it
  CONTRIBUTING.md, CODE_OF_CONDUCT.md, TRANSLATING.md
                                   this file, how we treat each other, how to add or correct a language
  TRADEMARKS.md                    what the name and icon may be used for
  images/                          screenshots and the icon the READMEs show

licenses/                          what the Mac package and the APK bundle, and every license text;
                                   both apps carry them

scripts/
  verify-crypto.sh                 proves the two crypto implementations agree, vector by vector
  verify-handshake.sh              runs the real Swift and Kotlin session code over loopback
  setup-android-signing.sh         creates the APK signing key and uploads it as secrets
  setup-macos-signing.sh           creates the Mac's self-signed certificate and uploads it as
                                   secrets; --local only imports it for local builds
  setup-notarization.sh            uploads the Developer ID certificate and Apple's key as secrets
  sign-apk.sh                      signs the APK with the old and the current key
  sign-aab.sh                      signs the Google Play bundle
  play.py                          puts a published build on Google Play and checks its text
  pin-cask.sh                      pins the stable DMG's checksum in Casks/andromac.rb
  translations.py                  how much of each language is translated; starts a new one
  bump-scrcpy.sh, bump-iroh.sh     move the bundled scrcpy and adb, and iroh, to the latest release
  iroh-licenses.py                 writes licenses/THIRD-PARTY-IROH.txt

.github/
  workflows/build.yml              verify, test, build both apps; started by hand it also publishes, on Google Play too
  workflows/codeql.yml             CodeQL and zizmor on the workflow files
  workflows/updates.yml            weekly: opens a pull request when scrcpy or iroh has a new release
  workflows/dependabot.yml         merges a minor or patch update of the Android build once the owner approved it and every check passed
  workflows/dependencies.yml       tells GitHub which libraries the APK ships, for security alerts
  workflows/retry.yml              starts a build again when GitHub had no Mac for it
  scripts/                         the Python behind bump-scrcpy.sh, and the tests of the merge gate,
                                   of what may publish and of play.py
  dependabot.yml                   weekly updates for the actions and the Gradle plugins
  ISSUE_TEMPLATE/, PULL_REQUEST_TEMPLATE.md

android/                           minSdk 29; Compose, Material 3, iroh and Bouncy Castle
  app/src/main/kotlin/dev/andromac/
    core/                          platform-free: Crypto, Session, Protocol, Store, Link, Version,
                                   FileNames, NetworkInfo, MacPick, NotificationImage, Sms,
                                   ReconnectPolicy, CopySignals
    net/                           LinkService (connect loop, backoff, dispatch), Discovery (mDNS
                                   only while there is no connection), Remote (iroh), BootReceiver
    feature/                       one file per synced thing: NotificationRelay, ClipboardBridge,
                                   CopyWatcher, BatteryReporter, MediaBridge, SystemBridge,
                                   FileTransfer, FindPhone, LauncherApps, UpdateCheck, Updater,
                                   and their helpers
    ui/                            the home screen, sharing, the clipboard history and the remote
      setup/, settings/            first launch, pairing and permissions; the settings pages
      main/, components/, theme/   the home screen's parts, the shared ones, colors and shapes
  app/src/play/                    what the Google Play edition takes out of the manifest
  app/src/main/res/                values/ is English, the base language; values-<code>/ is a translation
  vectors/                         runs Crypto, Session and Protocol on a plain JVM for the scripts
    src/test/                      JVM unit tests

macos/                             Swift package, swift-tools 6.4, macOS 14+, iroh is the only dependency
  build.sh                         builds and packages the .app, sets the version, signs it
  scripts/                         fetch-scrcpy.sh, update-strings.sh, build-call-line.sh, make-dmg.sh, make-pkg.sh
                                   for the App Store, and the two that measure the panel and the text code (PERF.md)
  Sources/AndroMacKit/             platform-free: Crypto, Session, Wire, Version, SealedFile, SMS,
                                   Scrcpy, VerificationCode, LiveActivity and the other rules with tests
  Sources/AndroMac/                the app, one folder for each area:
    App/                           launch, AppState, Store, permissions, the menu bar icon
    Link/                          Server (Bonjour, handshake limits, dispatch), pairing, iroh
    Notifications/, Clipboard/, Files/, CallsAndMessages/, PhoneScreen/, Control/
                                   what comes from the phone, and the Mac under the phone's control
    Panel/, Window/                the menu bar panel and live activities; the window and its settings
    Updates/, Design/              the updater; colors, spacing, motion and shared views
    AppStore/                      stands in for what the App Store edition leaves out
  Sources/IrohLib/                 iroh's generated Swift file, unmodified
  Sources/SelfTest/                the vector printer and handshake responder the scripts use
  CallLine/                        the small Java program that carries a call's sound; built into Resources/call-line.jar
  ShareExtension/                  Send to Android in Finder's Share menu
  BannerHelper/                    shows a phone app's notifications under that app's own name
  WidgetExtension/                 the battery widget; only in builds signed with a Developer ID
  Resources/                       Info.plist, entitlements, the icon, Localization/ with one .lproj for each language
  Tests/                           Swift Testing unit tests, and recorded GitHub release JSON
```
