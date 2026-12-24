# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Stack

- macOS: SwiftUI with AppKit where SwiftUI falls short; menu bar app (MenuBarExtra panel) plus one main window. Supports macOS 14 and later: Liquid Glass on macOS 26, the same layout on plain materials on 14 and 15.
- Android: Jetpack Compose with Material 3 (Expressive components). minSdk 29, targetSdk 37.

## Users

People who use an Android phone with a Mac and install AndroMac themselves from GitHub or Homebrew. They speak Turkish or English. First-time setup (pairing, permissions) and everyday use matter equally: the setup has to be understandable without help, and daily use has to be quick and glanceable.

## Product Purpose

Keeps an Android phone and a Mac in sync over Wi-Fi, and from other networks once the user turns that on: battery, notifications, clipboard, media, files, SMS, calls and screen mirroring. Success means the user stops noticing the two devices are separate: a copy on one is on the other, a notification on the phone is on the Mac, without opening anything.

## Positioning

No account or cloud service. Devices pair and sync directly with end-to-end encryption over Wi-Fi. Away from home they use iroh once it is turned on, or the user’s own VPN. Free and open source. Built for the lowest possible energy use on the phone (no periodic timers there; the Mac drives keep-alive).

## Operating Context

- Mac: lives in the menu bar; the panel is opened many times a day for a glance (battery, latest clipboard, recent notifications) and quick actions (ring, media, files). The main window holds Messages, the notification and clipboard histories, apps and Settings.
- Phone: mostly runs in the background (foreground-service notification, Quick Settings tiles, share sheet). The app is opened for setup, permissions, settings and connection changes.
- Android's clipboard limits shape the flows: reading needs a focused helper or the optional accessibility service.

## Capabilities and Constraints

- Features: see README.md Features list; docs/GUIDE.md explains each setting.
- Several phones per Mac and several Macs per phone.
- Pairing starts on Wi-Fi. A paired phone learns the Mac’s VPN addresses, can use an address entered by the user, and reaches the Mac over iroh when that is on.
- Every user-facing string exists in English and Turkish on both platforms (macOS Localizable.strings checked by `update-strings.sh --check`).
- Updates install themselves (GitHub releases, Homebrew on Mac).

## Brand Commitments

- Name: AndroMac. App icon in docs/images/icon.svg.
- Copy: plain and short; no developer status, filler, or periods after headings. Turkish product text, English for public docs (README in both).

## Evidence on Hand

- Screenshots: docs/images, all rendered from the apps with sample data.
- No testimonials, user counts or benchmarks beyond the GitHub badges; do not invent any.

## Product Principles

1. Glance first: the most-used state (connection, battery, last clipboard, newest notification) is readable without a click.
2. Native over custom: each platform looks and behaves like its own system apps.
3. Nothing happens behind the user's back: every permission and background action is explained where it is asked for.
4. Quiet by default: no notifications, prompts or focus changes the user did not cause.
5. Works on Wi-Fi without internet. Away from home, paired devices use iroh, off until the user turns it on, or the user’s VPN.

## Accessibility & Inclusion

Follow each platform's accessibility conventions: VoiceOver and TalkBack labels, Dynamic Type / font scale, Reduce Motion, keyboard navigation on the Mac, sufficient contrast in light and dark.
