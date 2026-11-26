# UI redesign: Android, macOS and landing

Date: 2026-11-26. Status: approved by the owner 2026-11-26.

## Intent

The owner liked the Claude Design mockups and wants them in the real apps and on the site:
current platform design languages (Material 3 Expressive on Android, Liquid Glass on macOS),
their motion and effects, applied to every screen, not only the ones that were drawn.
`PRODUCT.md` (repo root) is the product brief: users, principles (glance first, native over
custom, nothing behind the user's back, quiet by default), accessibility.

Reference mockups: the source of each artboard is exported to `docs/design/` (open a
`.dc.html` in a browser for structure, colours, type and spacing; the canvases below render them):

| Surface | Canvas | Artboards |
|---|---|---|
| Android | https://claude.ai/artifact/PqiitPqXyEj675iZL9T1W6 | Home (connected), Pairing (compare code) |
| macOS | https://claude.ai/artifact/LbsvsoSspPuG86vuRxBdvb | Menu bar panel, Main window (Notifications) |
| Landing | https://claude.ai/artifact/HjKS2b2bSMwtKJjKT4BMej | Interactive scroll page |

## Goals

- Android: every screen rebuilt in Jetpack Compose with Material 3 Expressive: dynamic color
  (seed `#00658B` when dynamic color is off or unavailable), light and dark, expressive shapes
  and shape morph on toggles, spring motion, predictive back, edge-to-edge.
- macOS: menu bar panel and main window match the mockups; Liquid Glass (`glassEffect`,
  `GlassEffectContainer`, glass button styles) on macOS 26, the same layout on plain materials on
  14 and 15. Same treatment for Onboarding, Pairing, Update and every Settings page.
- Landing: the Claude Design landing applied to the `landing` branch, on top of its unpushed local
  changes (SEO, animation, hero), EN and TR.
- README screenshots (EN/TR) and the landing previews updated to the new UI.

## Landing requirements carried over (session "Google Ads yapılabilirliği", 2026-11-26)

The landing design was made in that session; this work continues it. What the owner asked there
and must survive:

- Brand: navy + mint, Schibsted Grotesk. Not Stitch's fonts or claims (no F-Droid, no "TLS 1.3",
  no "zero telemetry" marketing).
- EN/TR: the design's language toggle maps to the existing `/` and `/tr/` pages (kept separate for
  SEO, `hreflang` stays); the toggle switches page, device-screen texts follow the page language.
- Live numbers: GitHub stars, total downloads, latest version, licence, fetched at runtime from the
  GitHub API with the design's values as no-JS fallback.
- Golden-ratio system from the design: type 18/29/47/76 px, Fibonacci spacing 8–144, 38.2/61.8
  columns; section gaps 144 px (89 mobile).
- Hero: Mac panel large and in front, phone at real relative size (1.016× panel width), cut only
  at the bottom, notifications never over content; copy animation (code flies from phone to the
  panel's clipboard row); no hover-only scaling; Reduce Motion respected.
- Copy: plain, no AI patterns (humanizer pass), EN and TR written natively.
- Google Ads "authoritative distribution site": permissions section ("What the apps ask for"),
  `/privacy/` + `/gizlilik/`, direct DMG/APK downloads from the site, licence link, no
  sensitive-clipboard claim anywhere. Lighthouse mobile SEO 100 and Accessibility 100 must hold.
- Publishing is a live step (`gh workflow run pages.yml`): asked once before running.
- The three Stitch ideas that session proposed are applied (owner: "son konuştuklarımızı unutma"):
  stats strip inside one card with large numbers, install as three cards each with its own button
  (Mac download, Android app, pairing code preview), closing CTA inside a large rounded panel.
- Nothing is pushed or published during this work: main, the landing branch and the site stay
  local until the owner tests on localhost and says so.

## Non-goals

- No new features, no behaviour change: same settings, same flows, same strings where they still fit.
- No protocol, crypto, networking or energy behaviour change.
- No new release: work goes to `main` (nightly) as with the ongoing UI refresh.

## Anti-goals (a failure even if it works)

- AI look: purple-blue gradients, glow, emoji icons, blobs (owner's standing rule).
- Custom chrome that fights the platform: fake glass on macOS 26, iOS-looking Android, Material on Mac.
- Motion that ignores Reduce Motion / animator duration scale, or steals focus.
- A permission, notification or background action that appears without the user causing it.
- Losing a Turkish or English string, or a TalkBack/VoiceOver label.

## Constraints

- Android: `minSdk` 29, `targetSdk`/`compileSdk` 37, Java 21. Today the app has **no
  dependencies** (`android/app/build.gradle.kts`); this redesign adds AndroidX Compose (BOM),
  Material 3 (the version that ships the Expressive APIs), Activity Compose, and the Kotlin Compose
  compiler plugin. Nothing else (no navigation library unless a screen truly needs it, no image
  library, no DI). Release keeps R8 + resource shrinking; record the APK size before and after.
- Strings stay in `res/values/strings.xml` and `res/values-tr/strings.xml` (`stringResource`).
- macOS: SwiftUI with AppKit where needed, macOS 14+. Localizable strings checked by
  `update-strings.sh --check`.
- Library APIs are checked against current docs (context7) before use, not from memory.
- Git: commits land on `main` through the temporary-branch → fast-forward flow; conventional
  commits; one logical change per commit; no co-author lines; `Verified:` line in each message.

## Approaches

1. **All Android screens to Compose at once** (picked by the owner). The full design (shape
   morph, springs, predictive back) only exists in Compose; one look across the app. Costs: every
   screen rewritten, first dependencies, larger APK.
2. Home and Pairing in Compose, other screens stay XML with matching colours and shapes. Faster,
   but two visibly different screen families.
3. Restyle XML only with Material Components. Rejected: Expressive components are Compose-only.

How the work is built (builder's call, stated here): three independent streams in separate git
worktrees, each with its own agent, merged and checked by the lead session:

- **Android stream**: theme + shared components first, then screens in groups (main/pairing/
  onboarding/connection; settings pages; history/apps/share/help).
- **macOS stream**: shared glass components + theme, then panel, main window, settings pages,
  onboarding/pairing/update windows.
- **Landing stream**: in `~/Workspace/AndroMac-landing` (`landing` branch).

## Decided

- Android approach 1. Mockups are the reference for look; screens that were not drawn follow
  the same system (cards, list rows, toggle tiles, section headers).
- Existing activities stay as entry points (manifest, intents, share target, Quick Settings tiles,
  notification actions keep working); each activity's content becomes Compose. Business logic in
  `core/`, `net/`, `feature/` is untouched.
- Turkish product copy; English for public docs.

## Verification (done before anything is called finished)

- Android: `:app:assembleDebug` and `:app:assembleRelease`, `:vectors:test`; every screen opened on
  the emulator in light and dark, font scale 1.3, TalkBack labels spot-checked; screenshots kept.
  Real-device pass on the owner's phone when it is available (reported separately).
- macOS: `macos/build.sh`, `swift test`, `update-strings.sh --check`; panel opened from the real
  menu bar (CGEvent), main window and each settings page captured on macOS 26; a macOS 14/15
  check reported as not done if no such machine is available.
- Landing: rendered at 390 and 1280 px, EN and TR, in headless Chrome; Lighthouse accessibility.
- `scripts/verify-crypto.sh` and `verify-handshake.sh` still pass (nothing there should change).

## Builder questions settled (lead's calls, open to the owner's correction)

- **Landing local changes**: the unpushed edits in `~/Workspace/AndroMac-landing` (SEO, animation,
  hero) are committed first as their own commit, then the landing design is applied on top:
  `docs/design/landing/Landing.dc.html` decides layout and look; existing copy, SEO tags,
  structured data, download links, EN/TR pages and the privacy page stay. The hero phone stays the
  HTML drawing until a real screenshot exists (open item already recorded).
- **Which Android surfaces count as screens**: every activity with visible UI is rebuilt
  (Main, Onboarding, Connection, Settings and its sub-pages, Permissions, Apps, Clipboard history,
  Help, Mac picker / pairing / update dialogs as Compose dialogs or sheets). Transparent or
  focus-helper activities (`ClipActivity`/clip helper, `ShareActivity`'s invisible path,
  `BluetoothPairActivity`'s system flow) keep their window behaviour; only any visible UI they show
  gets the new style. Quick Settings tiles, notifications and the share sheet are system-drawn:
  only icons are touched, and only if they no longer match.
- **State**: Compose state reads and writes the same SharedPreferences keys; no key renames, no
  migration. Settings may be regrouped the way the mockups group them; nothing is removed.
  Predictive back and edge-to-edge are accepted behaviour changes.
- **Size and energy**: no hard ceiling. Compose is only loaded when an activity opens; the
  background service, receivers and tiles must not touch Compose classes (check). Report release
  APK size before/after.
- **Versions** (owner: newest stable, current docs): stable releases only, no alpha/beta/rc.
  Checked 2026-11-26 on Google Maven: Compose BOM `2026.11.01`, Material 3 `1.5.0` (stable, ships
  `MaterialExpressiveTheme`/`MotionScheme`; some Expressive components may still need the
  `ExperimentalMaterial3ExpressiveApi` opt-in, which is allowed). AGP, Kotlin, Swift toolchain and
  landing libraries likewise at their latest stable. Every API is checked against current docs
  (context7) before use.
- **Machines**: the build Mac runs the newest macOS (Liquid Glass path). No macOS 14/15 machine:
  the fallback path is compiled and reviewed but reported as not run.
- **Screenshots**: README and landing previews are real captures from the finished apps, taken in
  a final step after the Android and macOS streams merge.

## Left to the builder

- Component choices, and file layout under `ui/`.
- How screens not in the mockups are laid out, within the system above.
- Splitting the work into commits.
