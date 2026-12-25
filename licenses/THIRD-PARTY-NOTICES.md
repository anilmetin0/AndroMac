# Third-party notices

The Android app contains the AndroidX and Kotlin libraries listed under
[Android app](#android-app), and Bouncy Castle. Both apps contain iroh.

## iroh 2.0.0, in both apps

- Copyright 2025 N0, INC.
- License: MIT or Apache License 2.0
- Source: https://github.com/n0-computer/iroh-ffi/tree/v2.0.0
- Used for reaching the Mac from another network. The library is the one its authors publish, unmodified;
  the Mac app also contains its generated Swift file, `macos/Sources/IrohLib/IrohLib.swift`.

The library is written in Rust. Its crates, with their licenses and texts, are listed in
[`THIRD-PARTY-IROH.txt`](THIRD-PARTY-IROH.txt), which is in both apps too.
`scripts/iroh-licenses.py` writes that file.

## Mac app

The macOS release package ships two separate programs
for screen mirroring as published by their authors, unmodified apart from being re-signed with
the app (and adb being thinned to arm64). AndroMac starts them as child processes and does not
link to them. `macos/scripts/fetch-scrcpy.sh` pins the exact release and its SHA-256.

The license copies sit in `Contents/Resources/Licenses/`: `scrcpy-LICENSE.txt`, the texts in
this folder and this file, next to AndroMac's own `AndroMac-LICENSE.txt` and
`AndroMac-NOTICE.txt`. Settings opens that folder.

The versions below describe the app bundle. Optional updates come directly from Genymobile’s
GitHub releases and keep the release’s LICENSE alongside the tools in Application Support.

### scrcpy 5.2

- Copyright (C) 2018 Genymobile, Copyright (C) 2018-2026 Romain Vimont
- License: Apache License 2.0, included in the app as `Contents/Resources/Licenses/scrcpy-LICENSE.txt`
- Source: https://github.com/Genymobile/scrcpy/tree/v5.2
- Files in the bundle: `Contents/MacOS/scrcpy`, `Contents/Resources/scrcpy-server`,
  `Contents/Resources/scrcpy.png` (the mirroring window's icon)

The `scrcpy` binary is the static macOS build from the scrcpy release. It contains:

| Component | Version | License | Text | Source |
|---|---|---|---|---|
| FFmpeg | 9.1 | LGPL 2.1 or later | `LGPL-2.1.txt` | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz |
| libusb | 1.0.30 | LGPL 2.1 or later | `LGPL-2.1.txt` | https://github.com/libusb/libusb/tree/v1.0.30 |
| dav1d | 1.5.5 | BSD 2-Clause | `dav1d-LICENSE.txt` | https://downloads.videolan.org/pub/videolan/dav1d/1.5.5/dav1d-1.5.5.tar.xz |
| SDL | 3.4.22 | zlib | `SDL-LICENSE.txt` | https://github.com/libsdl-org/SDL/tree/release-3.4.22 |

The scripts that build it from those sources, with the exact configure flags, are in
[`app/deps/`](https://github.com/Genymobile/scrcpy/tree/v5.2/app/deps) and
[`release/`](https://github.com/Genymobile/scrcpy/tree/v5.2/release) of the scrcpy repository.
If one of these links stops working, open an issue in the AndroMac repository: for at least three
years after a release that contains them, the source of its FFmpeg and libusb is provided on request.
To use a different build, delete `scrcpy`, `adb` and `scrcpy-server` from the bundle and install
scrcpy with Homebrew; AndroMac then uses that copy.

### Android Debug Bridge (adb), platform-tools 37.0.4

- Copyright (c) 2006-2009, The Android Open Source Project
- License: Apache License 2.0 (the same text in `scrcpy-LICENSE.txt`)
- The libraries inside adb, such as BoringSSL and Protocol Buffers, have their notices in
  `platform-tools-NOTICE.txt`, Google's own file. It covers all of platform-tools, so it also
  names programs that AndroMac does not ship.
- Source: https://android.googlesource.com/platform/packages/modules/adb/
- File in the bundle: `Contents/MacOS/adb`, thinned to arm64, otherwise as shipped in the scrcpy
  release, which takes it from `platform-tools_r37.0.4-darwin.zip`.

## Android app

The APK contains these libraries, unmodified apart from the build removing unused code. All but
[Bouncy Castle](#bouncy-castle-187) are under the Apache License 2.0, whose text is in
[`Apache-2.0.txt`](Apache-2.0.txt) and in the APK as
`assets/licenses/Apache-2.0.txt`, next to this file, AndroMac's own `LICENSE.txt` and `NOTICE.txt`.

Most icons are Google's Material Icons, https://github.com/google/material-design-icons, also under the
Apache License 2.0.

AndroidX, Copyright (C) The Android Open Source Project, https://github.com/androidx/androidx:

| Library | Version |
|---|---|
| `androidx.compose.animation`, `foundation`, `material` (ripple), `runtime`, `ui` | 1.13.1 |
| `androidx.compose.material3` | 1.5.0 |
| `androidx.activity` | 1.13.1 |
| `androidx.annotation`, `annotation-experimental` | 1.10.0, 1.4.1 |
| `androidx.arch.core` | 2.2.0 |
| `androidx.autofill` | 1.0.0 |
| `androidx.collection` | 1.6.0 |
| `androidx.concurrent:concurrent-futures` | 1.1.0 |
| `androidx.core`, `core-viewtree` | 1.19.0, 1.0.0 |
| `androidx.customview:customview-poolingcontainer` | 1.0.0 |
| `androidx.emoji2` | 1.7.0 |
| `androidx.graphics:graphics-path`, `graphics-shapes` | 1.1.0, 1.0.1 |
| `androidx.interpolator` | 1.0.0 |
| `androidx.lifecycle` | 2.10.0 |
| `androidx.navigationevent` | 1.1.0 |
| `androidx.profileinstaller` | 1.4.0 |
| `androidx.savedstate` | 1.5.0 |
| `androidx.startup` | 1.1.1 |
| `androidx.tracing` | 1.2.0 |
| `androidx.versionedparcelable` | 1.1.1 |
| `androidx.window` | 1.5.0 |

Libraries by others, which AndroidX brings along:

| Library | Version | Copyright | Source |
|---|---|---|---|
| Kotlin standard library | 2.5.0 | JetBrains s.r.o. and respective authors and developers | https://github.com/JetBrains/kotlin |
| kotlinx.coroutines | 1.9.0 | JetBrains s.r.o. and Kotlin Programming Language contributors | https://github.com/Kotlin/kotlinx.coroutines |
| kotlinx.serialization (core) | 1.7.3 | JetBrains s.r.o. and Kotlin Programming Language contributors | https://github.com/Kotlin/kotlinx.serialization |
| JetBrains annotations | 23.0.0 | JetBrains s.r.o. | https://github.com/JetBrains/java-annotations |
| Guava `listenablefuture` | 1.0 | The Guava Authors | https://github.com/google/guava |
| Java Native Access (JNA) | 5.17.0 | Timothy Wall and contributors | https://github.com/java-native-access/jna |
| JSpecify | 1.0.0 | The JSpecify Authors | https://github.com/jspecify/jspecify |

To list them again after an update, run this in `android/`:
`./gradlew :app:dependencies --configuration releaseRuntimeClasspath`.

### Bouncy Castle 1.87

- Source: https://github.com/bcgit/bc-java
- Used for ML-KEM in the handshake with the Mac.

```
MIT License (https://opensource.org/licenses/MIT)

Copyright (c) 2000-2026 The Legion of the Bouncy Castle Inc. (https://www.bouncycastle.org).
Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
associated documentation files (the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge, publish, distribute,
sub license, and/or sell copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions: The above copyright notice and this
permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT
OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```
