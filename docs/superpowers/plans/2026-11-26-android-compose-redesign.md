# Android Compose Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild every visible Android screen in Jetpack Compose with Material 3 Expressive, matching `docs/design/android/*.dc.html`, with no behaviour change.

**Architecture:** Each existing activity keeps its manifest entry, intents and logic; its `setContentView(R.layout…)` UI becomes `setContent { AndroMacTheme { … } }`. A shared theme and a small component set under `ui/theme` and `ui/components` carry the look. `core/`, `net/`, `feature/` are not touched.

**Tech Stack:** AGP 9.5.1 (built-in Kotlin 2.4.21), Kotlin Compose compiler plugin 2.4.21, Compose BOM 2026.11.01, Material 3 1.5.0, activity-compose (BOM-aligned latest stable).

**Spec:** `docs/superpowers/specs/2026-11-26-ui-redesign-design.md`

## Global Constraints

- Stable releases only (no alpha/beta/rc); `ExperimentalMaterial3ExpressiveApi` opt-in allowed. Check every API in current docs (context7; if the MCP errors, the Context7 HTTP API with `$CONTEXT7_API_KEY` from `~/.secrets`).
- `minSdk` 29, `targetSdk`/`compileSdk` 37, Java 21. Only dependencies: compose BOM, material3, activity-compose, ui-tooling-preview (+ ui-tooling debugImplementation). No navigation, image, DI library.
- Seed colour `#00658B` when dynamic colour is off/unavailable (API < 31); light and dark.
- Strings only from `res/values/strings.xml` + `res/values-tr/strings.xml` (`stringResource`); every new string in both.
- SharedPreferences keys unchanged; nothing removed; regrouping allowed.
- Background code (`LinkService`, receivers, tiles, `NotificationRelay`, `CopyWatcher`, `App`) must not reference any `androidx.compose` class.
- Transparent activities (`TransparentTheme`: clip helper, share invisible path, Bluetooth pair) keep window behaviour.
- No AI look: no gradients/glow/emoji; icons from existing vector drawables (`painterResource`), not material-icons-extended.
- Touch targets ≥ 48 dp; every icon-only control has `contentDescription`; honour animator duration scale (Compose does) and font scale.
- Commits: conventional, one logical change each, `Verified: <command>` line, no co-author line.

## Review Focus

1. Font scale 1.3 and Turkish (longer) strings: rows wrap, nothing clipped; checked in Task 6 screenshots at `font_scale 1.3` with `tr` locale.
2. Opening the app while not paired / Mac not found: Main shows the "To connect" steps, not the connected card; Task 3 screenshots both states.
3. Process restart from a notification or tile intent into a non-launcher activity: screen renders with current prefs; Task 6 launches each activity with `am start -n`.
4. Dark theme on API 29–30 (no dynamic colour): seed scheme dark variant used; Task 6 runs one API 30 emulator image if installed, else reported as not run.
5. Release build with R8: Compose screens still render (no stripped classes); Task 6 installs the release APK and opens every screen.

---

### Task 1: Compose build setup

**Files:**
- Modify: `android/build.gradle.kts` (add `org.jetbrains.kotlin.plugin.compose` 2.4.21 `apply false`)
- Modify: `android/app/build.gradle.kts` (apply plugin; `buildFeatures { compose = true }`; dependencies; remove the "No dependencies" comment, replace with one line naming why these exist)
- Create: `android/app/src/test/kotlin/dev/andromac/NoComposeInBackgroundTest.kt` only if `app` has a unit-test source set; otherwise the check is the grep in Step 3.

- [ ] **Step 1:** Record baseline: `android/gradlew -p android :app:assembleRelease` then `ls -l android/app/build/outputs/apk/release/*.apk` → note size in the commit message.
- [ ] **Step 2:** Add plugin + deps (versions from Tech Stack, BOM-managed artifacts unversioned).
- [ ] **Step 3:** Verify: `android/gradlew -p android :app:assembleDebug :app:assembleRelease :vectors:test` → BUILD SUCCESSFUL; `grep -rl "androidx.compose" android/app/src/main/kotlin/dev/andromac/{net,core,feature} android/app/src/main/kotlin/dev/andromac/App.kt` → no output.
- [ ] **Step 4:** Commit `build(android): add Jetpack Compose and Material 3`.

### Task 2: Theme and shared components

**Files:**
- Create: `ui/theme/AndroMacTheme.kt` — `@Composable fun AndroMacTheme(content: @Composable () -> Unit)`: `MaterialExpressiveTheme` with `dynamicLight/DarkColorScheme` on API ≥ 31, else light/dark schemes generated from seed `#00658B` (take tones from the mockup: primary `#00658B`, primaryContainer `#C5E7FF`, onPrimaryContainer `#001E2D`, surface `#F6FAFE`, surfaceContainer `#EAEEF2`), `MotionScheme.expressive()`, Roboto Flex is not bundled: system font.
- Create: `ui/theme/EdgeToEdge.kt` — `fun ComponentActivity.setAndroMacContent(content: @Composable () -> Unit)` = `enableEdgeToEdge()` + `setContent { AndroMacTheme(content) }`. Replaces `Insets.kt` usage (delete `Insets.kt` in Task 5 once unused).
- Create: `ui/components/Scaffolds.kt` — `AndroMacScaffold(title: String, onBack: (() -> Unit)?, actions: @Composable RowScope.() -> Unit = {}, content: LazyListScope.() -> Unit)`: `LargeFlexibleTopAppBar` (or `LargeTopAppBar` if the flexible one is not in 1.5.0) with exitUntilCollapsed scroll behaviour, `LazyColumn` with 16 dp side padding, 16 dp gaps.
- Create: `ui/components/Rows.kt` — `SectionHeader(text)`, `GroupCard(content)` (surfaceContainer, 28 dp radius, rows inside, `ListItem` based), `NavRow(icon: Int, title: String, subtitle: String?, onClick)`, `SwitchRow(title, subtitle, checked, onCheckedChange, enabled = true)` (whole row toggles, `Modifier.toggleable`), `StepRow(done: Boolean, title, subtitle)`.
- Create: `ui/components/Tiles.kt` — `ToggleTile(label: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit, modifier)`: 84 dp tall, shape animates 16 dp ↔ 28 dp corners and colour surfaceVariant ↔ primary using `MaterialTheme.motionScheme` spatial/effects specs; `Modifier.toggleable(role = Role.Switch)`; state text "Açık/Kapalı" from strings.
- Create: `ui/components/StatusCard.kt` — `ConnectionCard(state: CardState, onPrimary, onSecondary)` where `data class CardState(val title: String, val status: String, val connected: Boolean, val primaryLabel: String, val secondaryLabel: String?)`; primaryContainer bg, 32 dp radius, 56 dp icon box, status dot (green `#1E7A3C` when connected, outline otherwise) with `contentDescription` = status.

- [ ] **Step 1:** Implement the files above with `@Preview` (light, dark, fontScale 1.3) for each component.
- [ ] **Step 2:** Verify: `android/gradlew -p android :app:assembleDebug` → success; render previews via `:app:compileDebugKotlin` (previews compile).
- [ ] **Step 3:** Commit `feat(android): Material 3 Expressive theme and shared components`.

### Task 3: Main, pairing and connection screens

**Files:**
- Modify: `ui/MainActivity.kt` — UI to `MainScreen(...)` composable in new `ui/main/MainScreen.kt`; keep every existing callback/receiver/pref logic in the activity, pass state + lambdas down. Layout from `docs/design/android/Main.dc.html`: top bar (title, Help, Settings icon buttons) → `ConnectionCard` → when not paired/not found: `GroupCard` of `StepRow`s + "I can't connect" `NavRow` (existing guide), when connected: "Sync" 2×2 `ToggleTile` grid (Battery, Clipboard, Notifications, Media — same prefs as today's switches) → last-clipboard card (if the activity already has it; else skip, no new feature) → feature `NavRow`s for the settings pages the current main screen links to.
- Modify: `ui/MacPicker.kt`, `res/layout/dialog_pairing.xml` users → `ui/main/PairingSheet.kt`: `ModalBottomSheet` or full-screen per `Pairing.dc.html` (two 3-digit code boxes, "Aynı, eşleştir" filled 56 dp, "Farklı, iptal et" text button, lock line "Uçtan uca şifreli, yalnız bu Wi‑Fi'de" — add string EN/TR only if no equivalent exists).
- Modify: `ui/ConnectionActivity.kt`, `ui/ConnectionGuide.kt` → `AndroMacScaffold` + rows.
- Modify: `ui/OnboardingActivity.kt` (+ `view_onboarding.xml` users) → `HorizontalPager` pages with the same steps, progress segments as in the mockup.

- [ ] **Step 1:** Implement MainScreen + state class `data class MainUiState(...)` built from what `MainActivity` reads today.
- [ ] **Step 2:** Implement pairing, connection, onboarding.
- [ ] **Step 3:** Verify on emulator: `android/gradlew -p android :app:installDebug`; open Main not paired, then paired with the Mac (memory note: emulator needs `last_endpoint` pref), pairing sheet, connection, onboarding; `adb exec-out screencap -p > $TMPDIR/<screen>.png`; compare to the mockup; both light and dark (`adb shell cmd uimode night yes|no`).
- [ ] **Step 4:** Commit `feat(android): Compose main, pairing, connection and onboarding screens`.

### Task 4: Settings and sub-pages

**Files:**
- Modify: `ui/SettingsActivity.kt`, `ui/SettingsRows.kt` (rows become composables reusing `SwitchRow`/`NavRow`), `ClipboardSettingsActivity.kt`, `NotificationSettingsActivity.kt`, `SmsSettingsActivity.kt`, `FileSettingsActivity.kt`, `UpdateSettingsActivity.kt` (+ `dialog_update.xml` → Compose `AlertDialog`), `PermissionsActivity.kt` + `Permissions.kt` (permission rows with granted state and action button).

- [ ] **Step 1:** Port each page to `AndroMacScaffold`, same pref keys, same order unless grouping per mockup.
- [ ] **Step 2:** Verify each page on emulator (light/dark screenshot), toggle one switch per page and confirm the pref changed: `adb shell run-as io.github.anilmetin0.andromac.debug cat shared_prefs/andromac.xml | grep -v static_priv` (never print `static_priv`). Use the real debug package id from `adb shell pm list packages | grep andromac`.
- [ ] **Step 3:** Commit `feat(android): Compose settings pages`.

### Task 5: Lists, help, share, cleanup

**Files:**
- Modify: `AppsActivity.kt` (+ `item_app.xml`), `ClipboardHistoryActivity.kt` (+ `item_clip.xml`, `activity_clip_history.xml`), `HelpActivity.kt`, `ShareActivity.kt` (visible confirm UI only), `ClipActivity.kt`/`BluetoothPairActivity.kt` only if they draw UI.
- Delete: every `res/layout/*.xml` no longer referenced, `Insets.kt`, unused styles in `styles.xml`/`themes.xml` (keep `AppTheme` as window theme + `TransparentTheme`), unused colours.

- [ ] **Step 1:** Port lists to `LazyColumn` with `animateItem()`; swipe/long-press behaviour kept as today.
- [ ] **Step 2:** `grep -rn "R.layout\." android/app/src/main/kotlin` → no output; `android/gradlew -p android :app:lintDebug` → no new errors (UnusedResources warnings fixed).
- [ ] **Step 3:** Commit `refactor(android): drop XML layouts replaced by Compose`.

### Task 6: Verification sweep

- [ ] **Step 1:** `android/gradlew -p android :app:assembleDebug :app:assembleRelease :vectors:test` → success; release APK size vs Task 1 baseline into the commit/report.
- [ ] **Step 2:** Install release APK on emulator; `am start -n` every activity; screenshots light/dark; `adb shell settings put system font_scale 1.3` + `tr` locale screenshots; reset after.
- [ ] **Step 3:** `uiautomator dump` on Main and Settings: every clickable node has text or content-desc.
- [ ] **Step 4:** `scripts/verify-crypto.sh && scripts/verify-handshake.sh` → pass.
- [ ] **Step 5:** Report screenshots folder path and anything not run (API 30 image, real device).
