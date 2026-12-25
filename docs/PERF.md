# Performance

For contributors who change something that runs often or handles a lot of data: the panel, the lists, search,
notifications, clipboard text, and what crosses the link. Battery use has its own rules in [ENERGY.md](ENERGY.md).

One rule: a performance change comes with a before and after measurement on the same machine, and both figures go in
the commit message.

## How to measure

1. Build both versions optimized and give them the same input.
2. Throw away the first batch and take the median of at least seven.
3. Run in the order old, new, new, old. Load on the machine moves the figures more than most changes do.
4. Check that both versions produce the same output. A faster wrong answer is a bug.
5. Say what the figure leaves out: network, disk, drawing, phone storage.

Most figures below came from temporary harnesses that are not in the repository, and no test measures time. For what
the tools here do not cover, write a small program around the real function.

### Text code on the Mac

```sh
bench=$(mktemp -d)
swiftc -O -swift-version 6 -package-name AndroMac macos/Sources/AndroMacKit/{TextLimit,ClipboardMessage,SMS,VerificationCode,WebLink}.swift macos/scripts/measure-text.swift -o "$bench/measure"
"$bench/measure"
```

Run it from the repository root. It prints a line for each of eight workloads (clipboard messages, codes, links,
texts): the name, the median of seven batches in µs per operation, and a checksum that must not change.

### Layout of the menu bar panel

```sh
macos/build.sh
HOME=$(mktemp -d) ANDROMAC_DEMO=1 ANDROMAC_DEMO_ONSCREEN=1 ANDROMAC_DEMO_APPEARANCE=dark \
  macos/build/AndroMac.app/Contents/MacOS/AndroMac    # prints a window number and keeps running
# in a second terminal, while that window is in front, on a Retina display:
screencapture -o -x -l <window number> panel.png
uv run --with pillow --with numpy macos/scripts/measure-panel.py panel.png --compact
```

The script checks geometry, not speed. It prints PASS or FAIL with the measured and the expected points for the
panel's width, the four round shortcuts and the player, and exits with 1 on any FAIL. `--max-height 949` also limits
the height in points. This is the one check that needs a window on screen.

`ANDROMAC_DEMO=1` fills the Mac app with invented data and opens no port. Without `ANDROMAC_DEMO_ONSCREEN` it draws
one view offscreen, writes a PNG to `ANDROMAC_DEMO_OUTPUT` and exits. `ANDROMAC_DEMO_MANY=1` repeats the notifications
until the list scrolls, and `ANDROMAC_DEMO_LONG=1` adds names too long for the panel. `ANDROMAC_DEMO_PANEL` says what
starts open (`open`, `stack`, `detail`, `grow`, `growboth`, `photo`, `sound`). `ANDROMAC_DEMO_TAB` draws the window on
a page instead (`notifications`, `clipboard`, `calls`, `apps`).

### Checking that the output is the same

```sh
(cd macos && swift test)                     # search, previews, limits, codes, links, day groups
android/gradlew -p android :vectors:test     # file chunks, media, app modes, SMS, addresses
scripts/verify-handshake.sh                  # the Swift and Kotlin sessions talk over loopback
```

For traffic on a real link, use Metrics in the Mac's settings, described in [ENERGY.md](ENERGY.md#measurement).

## What the measurements taught

Each row is something a later change could undo by accident. The figures are from 2026-12-13, on a Mac the log did not
name. They describe the code and the test data of that day, so read them as the size of an effect, not as today's
times. Two pairs under one label are two runs.

### Mac app

In `macos/Sources/AndroMac/` (app) and `macos/Sources/AndroMacKit/` (kit).

| What to keep | Before → after | Where |
| --- | --- | --- |
| Compare the byte count with the limit before walking characters | 200 long texts: 13.98 → 0.79 ms | kit `TextLimit.swift` |
| Reuse one link detector and stop at the first good link | 62.67 → 5.60 µs; 2,900 links: 19,837–20,027 → 8.30–8.59 µs | kit `WebLink.swift` |
| Stop at the first valid code, at the first context word near it, and at the third usable button | early code in a long text: 1,470–1,488 → 75–76 µs, later 77.6 → 34.2 µs; 2,000 buttons: 2.46 → 1.13 ms | kit `VerificationCode.swift`, `NotificationAction.swift` |
| Rebuild a notification's text only when it has blank lines | short ASCII lines: 65.17 → 11.94 µs | kit `NotificationText.swift` |
| Derive a phone's ID once, not on every lookup, and write its hex digits directly | lookups with 8 phones: 67.99 → 0.116 ms; 1,000 IDs: 14.153 → 0.360 ms | kit `PairedDevice.swift`, `Hex.swift` |
| Make a clipboard preview in one pass over the bytes | long Turkish text: 5421 → 125 µs | kit `ClipboardPreview.swift` |
| Keep the previews while the clipboard list is open, and the lowercase texts during one search | ten search steps in the window: 1,554 → 313 ms; ten queries: 606.88 → 155.75 ms, 610.79 → 156.24 ms | app `ClipboardHistory.swift`, `NotificationHistory.swift` |
| Search Latin text, Turkish included, as bytes; other text the Swift way | 50 Turkish clips: 161.97 → 54.75 ms | kit `HistorySearch.swift` |
| Lowercase long non-ASCII Latin text with Foundation, except with a NUL, and check for composed Unicode (NFC) only after the first byte miss | first query, 50 clips: 59.80 → 9.61 ms; ten queries, 50 clips with İ: 990.09 → 103.20 ms, 518.14 → 58.42 ms | kit `HistorySearch.swift` |
| Filter a list once per redraw | 50 long clips: 195.06 → 65.61 ms | app `ClipboardList.swift`, `HistoryList.swift`, `AppsList.swift` |
| Give list rows an `==`, so unchanged rows are not built again | code and link lookups per search: 577.5 → 60; clipboard rows built: 312 → 46 | app `HistoryRow`, `ClipboardRow` |
| Measure a notification card once and share the result | code lookups while the panel opens: 64 → 9 | app `NotificationRow.Layout`, `.Words` in `PanelComponents.swift` |
| Give AppKit a height limit when it measures text | one long clip: 37.43 → 6.15 ms | app `ClipRow.textHeight` in `PanelComponents.swift` |
| Reuse the day's interval when grouping rows by day | 200 rows a minute apart: 95.09 → 8.87 µs, 95.87 → 8.88 µs | kit `HistoryDays.swift` |
| Keep the panel's notification stacks until the history changes | builds while the panel opens: 4 → 1 | app `NotificationHistory.menuStacks` |
| Look up the sender once per conversation, and publish texts only when they changed | 200 bubbles: 1783.46 → 114.15 µs; 200 identical answers: 1,000 → 0 publications | app `Messages.swift`, kit `SMS.swift` |
| Compare before assigning a `@Published` value, and publish the link counters once per message | 20 equal battery reports: panel body evaluated 20 → 0 times; 8,192 chunks and acks: 15.61 → 6.21 ms | app `AppState.refocus`, `LinkStats.swift` |
| Keep sound and playback, and each app icon, in an observable object of its own | 16 volume steps: panel and device list evaluated 16 → 0 times; 12 icons arriving: panel body 12 → 0 times | app `AppState.Controls`, `IconCache.swift` |
| Parse and sort the app list off the main actor | 2,000 apps, main actor: 1176.17 → 33.42 µs | app `Server.parseApps`, `AppModes.parse` |
| Check the banner and history switches before preparing a banner | 100 for the history only: 179.73 → 1.96 ms, 173.56 → 2.22 ms | app `NotificationMirror.show` |
| Clear a whole stack in one update | 50 cards: 885.02 → 22.46 µs | app `NotificationHistory.remove` |
| Encode, seal and write the histories on a queue; quit and Clear wait for it | 50 large clips, main actor: 5.176 → 0.021 ms | kit `HistoryWriter` in `SealedFile.swift` |
| Read and decrypt thumbnails off the main actor, and write icons on a serial queue of user-initiated priority | wait of the main queue: 991–1,041 → 45–48 µs and 212–216 → 94–95 µs | app `NotificationPicture` in `SharedViews.swift`, `IconCache.store` |

### Android app

On an API 37 emulator unless a row says otherwise. In `android/app/src/main/kotlin/dev/andromac/`.

| What to keep | Before → after | Where |
| --- | --- | --- |
| Clip a text without counting all of it | 2,048 characters: 7.8–9.3× faster | `core/Sms.kt` |
| Compare the player's state before encoding a cover | 100 tracks: 38.48 → 0.072 ms | `Media.updateAfter` in `core/Protocol.kt` |
| Drop position ticks without allocating | 4,096 ticks, two buttons: 0.849 → 0.046 ms, 312 → 0 bytes per call | `PlaybackShape` in `feature/MediaBridge.kt` |
| Draw an opaque sRGB cover once, already scaled | 1024 × 1024: 448.3 → 351.9 µs | `artwork` in `feature/MediaBridge.kt` |
| Compare a repeated notification field by field, not as one joined string | long repeat: 79.84 → 47.01 µs, 38.31 → 27.13 µs | `Content` in `feature/NotificationRelay.kt` |
| Take 120 characters of a copy before looking for its first line | 65,536 characters: 331 → 1.33 µs, 313 → 1.36 µs | `feature/ClipboardBridge.kt` |
| Share one decoded, sorted app list, with its sort keys, until an app is added or renamed, and rename without decoding it | 1,000 apps: 1923.35 → 2.79 µs, 1322.61 → 2.14 µs; a rename: 1,498 → 395 µs, 2,868 → 1,054 µs | `Store.appsByLabel`, `Store.recordApp` in `core/Store.kt` |
| Load 32 app icons first, then eight ahead of the scroll | first five of 200: 81.70 → 28.01 ms; a scroll step: 17.08 → 3.34 ms, 17.26 → 3.96 ms | `ui/settings/AppsActivity.kt` |
| Check only the required permissions on the home screen, and read the saved Macs once per refresh | home, paired and offline: 0.294 → 0.115 ms; list reads on opening Connection: 6 → 1 | `ui/HomeActivity.kt`, `ui/setup/ConnectionActivity.kt` |
| Parse IPv4 addresses by hand | 3.10–3.54 → 0.38–0.48 µs | `core/NetworkInfo.kt` |

### The connection between them

Measured between the API 37 emulator and the Mac over `adb reverse`, without Wi-Fi. Transfers used a file of
12,058,731 bytes. Kotlin paths start in the Android folder above, Swift paths in `macos/Sources/`.

| What to keep | Before → after | Where |
| --- | --- | --- |
| Write a chunk's Base64 straight into the frame. Escaped slashes also pushed frames over the 1 MiB limit | phone to Mac: 292.65 → 107.54 ms, 290.94 → 104.38 ms; worst chunk: 1,398,194 → 699,144 bytes | `Protocol.fileChunk` in `core/Protocol.kt` |
| On the Mac let `JSONEncoder` write the chunk's Base64, away from the main actor | encoding: 18.48 → 4.51 ms; the whole transfer did not change | `chunkJSON` in `AndroMacKit/FileNames.swift` |
| Decode large frames as single bytes when all are ASCII, and check eight bytes at a time | Mac to phone: 96.71 → 88.60 ms, then 88.00 → 83.25 ms and 82.90 → 78.24 ms | `Session.receive`, `isAscii` in `core/Session.kt` |
| Read, decode and write chunks off the main actor. This keeps the app responsive, not the transfer fast | wait of the main queue: read 237.58 → 6.73 µs, decode 326.38 → 5.48 µs, write 38.27 → 3.58 µs; transfer with the writes moved: 173.87 → 183.73 ms | `pump`, `chunk`, `writeChunk` in `AndroMac/FileTransfer.swift` |
| Encode notification pictures, app icons and covers straight into the frame, on the sender thread | eight pictures: 114.26 → 85.74 ms, 73.79 → 58.72 ms; eight large icons: 16.42 → 6.52 ms, 15.14 → 6.23 ms; a cover: 3.311 → 3.132 ms | `Notification`, `appIcon`, `MediaUpdate` in `core/Protocol.kt` |
| Keep the quoted start of each app's entry and add only the mode | 1,000 apps: 2235 → 320 µs, 1805 → 304 µs | `Protocol.appModes` in `core/Protocol.kt` |
| Count the bytes of an escaped text instead of encoding it twice | 200 long texts: 8.072 → 6.547 ms, 8.136 → 6.238 ms | `Sms.wireSize` in `core/Sms.kt` |
| Clip a copy on the Mac by counting scalars, and pick the encoder by how many escapes it has | 32,768 emoji: 1,271 → 145 µs, 1,134 → 143 µs | `AndroMacKit/ClipboardMessage.swift` |
| Skip the JSON encoder on the phone for a copy that needs no escapes | 65,536 ASCII: 334 → 85 µs, 407 → 178 µs | `Protocol.Clipboard` in `core/Protocol.kt` |
| Remember a session's last checked picture and the player's two button icons | eight equal pictures: 19.03 → 2.67 ms, 18.16 → 2.60 ms; 100 updates with icons: 27.38 → 1.13 ms | `ImageSlot`, `MediaIcons` in `AndroMacKit/NotificationImage.swift` |
| Compare ringer and volume before building the message | equal reports: 37.21 → 6.47 µs, 67.72 → 1.67 µs | `report` in `feature/SystemBridge.kt` |

## Tried and dropped

- `NSString` search in the histories without the limit to plain ASCII: it differed from Swift on 1,163 of 103,823 cases.
- Extra work before a search: a full byte scan of every text took early ASCII hits from 0.010 to 2.15 ms for 50 clips, and normalizing Unicode first took the first query on 50 clips with İ from 10 to 46 ms.
- Reusing a day's interval without checking its length and GMT offset: wrong days near clock changes.
- Comparing texts by their UTF-8 views: 1.42 ms, against 25.10 µs for the literal `NSString` comparison. Swift's `==` kept an old spelling of é.
- A moving deadline instead of the one-second save delay: no gain (362 µs per 50 updates).
- In the Mac views, moving the "copied" mark into the clipboard row lost the confirmation after a search, and splitting the device card gave fewer evaluations but no consistent gain in CPU time.
- A new list identity when a search starts, against a table view warning on macOS 27.3: clearing went from 66 to 142 ms and the warning stayed. A plain SwiftUI `List` shows it too.
- Utility priority for icon writes on the Mac: all six medians rose by 6–23%.
- Loading Android app icons only when their row shows: walking 40 rows went from 137 to 179 ms.
- A character loop to find the first line of a copy on Android: 280 → 580 µs and 317 → 667 µs.
- For Android covers, one direct draw for every format changed 8 of 160 test pictures, all RGB_565, and an 8 KiB starting buffer allocated more for small ones. For a player's icon, finding its edges in a raw pixel buffer was slower when the icon was empty.
- Putting a chunk's JSON together by hand on the Mac: 167 µs against 183 µs, not worth a second serializer.
- A US-ASCII decoder and a search for replacement characters: 1.24 ms, against 0.84 ms for the checked single-byte decoder.
- Decoding, hashing and writing a chunk in one task: 11.65 → 9.22 ms alone, but 176.00 ms against 168.07 ms in a real transfer.
- Slicing the encrypted data on the Mac saved about 11 µs per frame, and other Base64 decoders at most 71 µs: not worth the compatibility risk.
- For texts on Android, six bytes per character as an upper bound for the size: faster for short texts, slower for long ones. For copies, `JSONObject.quote` output copied into a second builder was slower with many escapes.

## 2026-12-24

### Pages of the Mac window

An optimized build with the demo's data, before and after flattening the lists (`CardColumn` in
`macos/Sources/AndroMac/Notifications/HistoryList.swift`). Main thread time in ms from the click to the drawn page, the lowest and
highest of the runs. Other pages moved within the noise.

| Page or action | Before | After |
| --- | ---: | ---: |
| Contacts | 57-72 | 24 |
| Recent calls | 76-86 | 42 |
| Calls, first opening | 123-127 | 90-103 |
| Scrolling the calls | 430-484 | 331-345 |

Opening the Sound section took about 7% fewer busy samples on the main thread (1866 → 1740).

### Continuous corners on Android

The same scroll through Settings on the API 37 emulator, debug build compiled with `speed`, quarter circles against
the continuous corner (`ui/theme/ContinuousCornerShape.kt`), two runs each in turn. The median frame took 17-20 ms
with either, and the share of late frames varied more between two runs of one build (2-17%) than between the two
shapes.
