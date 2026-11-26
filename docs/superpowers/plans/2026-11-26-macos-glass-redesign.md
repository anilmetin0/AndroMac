# macOS Liquid Glass Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the menu bar panel, main window and every other window match `docs/design/macos/*.dc.html` with native Liquid Glass on macOS 26+ and plain materials on 14–15, without behaviour change.

**Architecture:** Extend the existing `Theme.swift` glass helpers (already `#available(macOS 26.0, *)` gated) into a small set of reusable views in `PanelComponents.swift`/`SharedViews.swift`; restyle `MenuPanel.swift`, `MainWindow.swift`, `SettingsList.swift`, `Onboarding.swift`, `PairingWindow.swift`, `UpdateWindow.swift` with them. State and logic (`AppState`, `Store`, mirrors) untouched.

**Tech Stack:** Swift (newest stable toolchain on the build Mac), SwiftUI + AppKit, `glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`/`.glassProminent`, `matchedGeometryEffect`/`glassEffectID` for morphs.

**Spec:** `docs/superpowers/specs/2026-11-26-ui-redesign-design.md`

## Global Constraints

- macOS 14+ deployment target stays (`Package.swift` `.macOS(.v14)`); every glass API behind `#available(macOS 26.0, *)` with a material fallback (`.regularMaterial`/`.thinMaterial`) of the same layout.
- Check every SwiftUI/AppKit API in current Apple docs (context7; fallback Context7 HTTP API with `$CONTEXT7_API_KEY`).
- No fake glass on 26+ (no hand-made blur/gradient where the system glass exists); system colours (`.green`, `.blue`, `.red`, `.orange`, `.indigo`) for app-icon squares, not hex.
- Localizable strings: every new/changed key in EN and TR; `scripts/update-strings.sh --check` passes.
- Respect Reduce Motion (`@Environment(\.accessibilityReduceMotion)`), Reduce Transparency, keyboard navigation, VoiceOver labels on icon-only buttons.
- Panel and window rules already asked by the owner: Settings opens without jumping, opening Settings closes the panel, focus moves properly when the window is already open, open/close animations short and smooth (Apple default timing).
- No new features. Commits conventional with `Verified:` line, no co-author.

## Review Focus

1. Reduce Transparency on: glass becomes opaque and text keeps contrast; Task 5 screenshots with it on.
2. Two phones paired vs one: device segmented control only when ≥ 2; Task 2 checks both via `DemoMode`.
3. Long app names / Turkish strings in narrow panel (360 pt): truncate with ellipsis, no overlap; Task 2.
4. Panel opened, then Settings clicked while main window behind another app: window comes front, panel closes, no flicker; Task 3 with real CGEvent clicks.
5. macOS 14/15 fallback path compiles; reported as not run (no such machine).

---

### Task 1: Glass components

**Files:**
- Modify: `macos/Sources/AndroMac/Theme.swift` — keep existing helpers; add `struct GlassCard<Content: View>: View` (radius 18 panel / 16 window, glass on 26+, `.thinMaterial` + hairline stroke below), `struct AppIconSquare: View` (`init(systemImage: String, tint: Color, size: CGFloat = 22)`, continuous corner radius size×0.27), `struct SectionTitle: View` (`init(_ title: LocalizedStringKey, count: Int? = nil, trailing: AnyView? = nil)`).
- Modify: `PanelComponents.swift` — `ActionTile` (icon square + caption, 54 pt, glass interactive on 26+), `BatteryBadge(percent: Int, charging: Bool)`, `CodeCopyPill(code: String, action: () -> Void)` (`.glassProminent` on 26+).

- [ ] **Step 1:** Implement; add `#Preview` blocks for each in light/dark.
- [ ] **Step 2:** `macos/build.sh debug` → succeeds; `(cd macos && swift test)` → pass.
- [ ] **Step 3:** Commit `feat(macos): shared Liquid Glass components`.

### Task 2: Menu bar panel

**Files:** Modify `MenuPanel.swift`, `DeviceList.swift` (segmented device picker), `PanelComponents.swift`.

Layout per `docs/design/macos/Main.dc.html`, width 360: device segmented control (≥ 2 phones) → phone `GlassCard`: icon + name + status, `BatteryBadge`; media row (artwork, title, artist, prev/play/next) only when media is playing; 4 `ActionTile`s (Ring, Messages, Screen, Files) — keep the existing "more" menu items reachable → Clipboard section (`SectionTitle` with "All" link, 3 rows with source device label) → Notifications (`SectionTitle` with count + Clear; newest verification-code notification shows `CodeCopyPill`; others plain rows; existing Show more behaviour) → footer (Open window, quit/power). Wrap glass siblings in `GlassEffectContainer`.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** Run app with `DemoMode` (one and two phones), open the panel with a real CGEvent click on the status item, capture `screencapture -l <windowid>` (memory note: panel layer 101; set temporary device name "MacBook Pro" so the real Mac name never shows).
- [ ] **Step 3:** Commit `feat(macos): menu bar panel redesign`.

### Task 3: Main window

**Files:** Modify `MainWindow.swift`, `NotificationHistory.swift` view parts, `HistoryList.swift`, `ClipboardList.swift`, `AppsList.swift`, `Messages.swift` view parts.

Per `docs/design/macos/Window.dc.html`: `NavigationSplitView` with sidebar: phone card on top (name, status, battery), main group (Notifications, Messages, Clipboard, Apps) and "Settings" group with `AppIconSquare` rows; content: title, `.searchable` in toolbar, Clear button, app filter chips (from apps present in history), "Today/Yesterday" sections, notification rows as glass cards for the newest and plain rows after, thumbnails 56 pt, code copy pill.

- [ ] **Step 1:** Implement; keep Mission Control/⌘Tab window behaviour from the ongoing refresh.
- [ ] **Step 2:** Screenshot each sidebar page; check panel→Settings focus flow with CGEvent clicks.
- [ ] **Step 3:** Commit `feat(macos): main window redesign`.

### Task 4: Settings pages and secondary windows

**Files:** Modify `SettingsList.swift`, `Onboarding.swift`, `PairingWindow.swift`, `UpdateWindow.swift`, `Permissions.swift` view parts.

Settings pages use grouped `Form` (`.formStyle(.grouped)`) with `AppIconSquare` headers like System Settings; Pairing shows the two 3-digit code groups and "Match / Doesn't match" as in the Android mockup's logic (same flow as today); Onboarding and Update windows get glass backgrounds and prominent glass buttons.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `scripts/update-strings.sh --check` → pass; screenshot every settings page, onboarding, pairing, update window.
- [ ] **Step 3:** Commit `feat(macos): settings and secondary windows redesign`.

### Task 5: Motion and verification

- [ ] **Step 1:** Add morph transitions (`glassEffectID` + namespace) for Show more / collapse and media row appear; spring `.smooth` default; all gated by Reduce Motion.
- [ ] **Step 2:** `macos/build.sh` (release), `(cd macos && swift test)`, `scripts/update-strings.sh --check`, `scripts/verify-crypto.sh && scripts/verify-handshake.sh` → pass.
- [ ] **Step 3:** Screenshots with Reduce Transparency and Reduce Motion on (System Settings › Accessibility › Display, then reset).
- [ ] **Step 4:** Commit `feat(macos): glass transitions`; report screenshot paths and the not-run 14/15 path.
