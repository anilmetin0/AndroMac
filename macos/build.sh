#!/bin/bash
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
# Builds the AndroMac.app bundle. No Xcode project — SPM plus manual packaging is enough.
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${1:-release}"
OUT=build
# ANDROMAC_APPSTORE=1 builds the Mac App Store edition into its own folders: sandboxed, without scrcpy, adb,
# the banner helper, the updater and the Do Not Disturb shortcut (docs/RELEASING.md).
STORE="${ANDROMAC_APPSTORE:-}"
SCRATCH=()
[[ -n "$STORE" ]] && { OUT=build/appstore; SCRATCH=(--scratch-path .build-appstore); }
APP="$OUT/AndroMac.app"

# The native build system, because the newer default one links through clang with --sysroot, which
# stamps the deployment target (14.0) as the binary's SDK version. AppKit then runs the app in its
# pre-26 compatibility mode: no Liquid Glass window chrome, old sidebar, small panel corners.
# The constant values are what Siri and Shortcuts are told about the app, see Metadata.appintents below.
mkdir -p build/intent-phrases
echo '["AppIntent","AppEntity","AppEnum","EntityQuery","TransientEntity","DynamicOptionsProvider","AppShortcutsProvider","AppIntentsPackage"]' > build/intent-protocols.json
BUILD=(swift build -c "$CONFIG" --build-system native ${SCRATCH[@]+"${SCRATCH[@]}"} -Xswiftc -emit-const-values
    -Xswiftc -Xfrontend -Xswiftc -const-gather-protocols-file -Xswiftc -Xfrontend -Xswiftc "$PWD/build/intent-protocols.json")
"${BUILD[@]}"
BIN="$("${BUILD[@]}" --show-bin-path)/AndroMac"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AndroMac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources/Licenses" "$APP/Contents/Resources/Changes"
# The pictures of the changelog, for the window that shows what is new.
grep -ohE 'docs/images/[a-zA-Z0-9-]+\.webp' ../CHANGELOG*.md | sort -u | while read -r picture; do cp "../$picture" "$APP/Contents/Resources/Changes/"; done
cp ../LICENSE "$APP/Contents/Resources/Licenses/AndroMac-LICENSE.txt"
cp ../NOTICE "$APP/Contents/Resources/Licenses/AndroMac-NOTICE.txt"
cp ../licenses/THIRD-PARTY-IROH.txt "$APP/Contents/Resources/Licenses/"

# Screen mirroring: scrcpy and adb, fetched and checksum-verified by scripts/fetch-scrcpy.sh.
# Without them the app looks for a Homebrew scrcpy instead, so a plain source build still works.
if [[ -z "$STORE" && -d vendor/scrcpy ]]; then
    cp vendor/scrcpy/scrcpy vendor/scrcpy/adb "$APP/Contents/MacOS/"
    cp vendor/scrcpy/scrcpy-server vendor/scrcpy/scrcpy.png "$APP/Contents/Resources/"
    cp vendor/scrcpy/.version "$APP/Contents/Resources/scrcpy-version.txt"
    cp vendor/scrcpy/LICENSE "$APP/Contents/Resources/Licenses/scrcpy-LICENSE.txt"
    cp ../licenses/{THIRD-PARTY-NOTICES.md,LGPL-2.1.txt,SDL-LICENSE.txt,dav1d-LICENSE.txt,platform-tools-NOTICE.txt} \
        "$APP/Contents/Resources/Licenses/"
fi

# Shows a phone app's notifications under that app's own name (AppBanners.swift).
[[ -n "$STORE" ]] || swiftc -O -swift-version 6 -target "$(uname -m)-apple-macos14.0" -module-name AndroMacBanner \
    BannerHelper/main.swift Sources/AndroMacKit/AppBanner.swift -o "$APP/Contents/MacOS/AndroMacBanner"

# Version: CI supplies it (ANDROMAC_VERSION=1.0.0, ANDROMAC_BUILD=42, ANDROMAC_COMMIT=abc1234);
# locally it is the VERSION file, build 1, and the commit reads "local", as on Android.
PLIST="$APP/Contents/Info.plist"
: "${ANDROMAC_VERSION:=$(tr -d '[:space:]' < ../VERSION)}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $ANDROMAC_VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${ANDROMAC_BUILD:-1}" "$PLIST"
if [[ -n "${ANDROMAC_COMMIT:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :AndroMacCommit $ANDROMAC_COMMIT" "$PLIST"
fi

# The icon is generated from source (no binary in the repo); generated once and kept under build/.
ICNS="build/AppIcon.icns"
if [[ ! -f "$ICNS" || Resources/make-icon.swift -nt "$ICNS" ]]; then
    # `swift script.swift` (the interpreter) crashes on beta toolchains; compiling and running is reliable.
    swiftc -O Resources/make-icon.swift -o build/make-icon
    build/make-icon build/AppIcon.iconset >/dev/null
    for style in navy teal forest sunset graphite light; do build/make-icon "build/Icon-$style.png" "$style"; done
    iconutil -c icns build/AppIcon.iconset -o "$ICNS"
fi
cp build/Icon-{navy,teal,forest,sunset,graphite,light}.png "$APP/Contents/Resources/"     # Settings > App icon

# The sound of an incoming call, generated the same way.
if [[ ! -f build/ring.caf || Resources/make-ring.swift -nt build/ring.caf ]]; then
    swiftc -O Resources/make-ring.swift -o build/make-ring
    build/make-ring build/ring.caf
fi
cp build/ring.caf "$APP/Contents/Resources/AndroMac Ring.caf"

# The same icon in Icon Composer's layers (CFBundleIconName): macOS 26 and later draw it light, dark,
# clear or tinted, as System Settings says. Notification Center needs it too: it looks the icon up by
# bundle identifier and finds only Assets.car there. The .icns stays for older systems.
rm -rf build/Assets.xcassets && mkdir -p build/Assets.xcassets
# The GitHub mark beside the version, a template image: it takes the text colour it sits in.
MARK="build/Assets.xcassets/GitHubMark.imageset"
mkdir -p "$MARK" && cp Resources/GitHubMark.svg "$MARK/"
echo '{"images":[{"idiom":"universal","filename":"GitHubMark.svg"}],"info":{"version":1,"author":"xcode"},"properties":{"preserves-vector-representation":true,"template-rendering-intent":"template"}}' \
    > "$MARK/Contents.json"
xcrun actool build/Assets.xcassets Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
    --minimum-deployment-target 14.0 --app-icon AppIcon \
    --output-partial-info-plist build/assets-info.plist >/dev/null
cp "$ICNS" "$APP/Contents/Resources/AppIcon.icns"     # over the one actool writes
/usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :CFBundleIconName AppIcon" "$PLIST"

# Languages: English is the base language — the literals in the source code are the keys, so
# en.lproj maps every key to itself and every other .lproj is a translation. The folders decide
# which languages the app has.
# Loaded through Bundle.main; the SwiftPM resource bundle (Bundle.module) is not used.
for lang in Resources/Localization/*.lproj; do
    mkdir -p "$APP/Contents/Resources/$(basename "$lang")"
    cp "$lang"/*.strings* "$APP/Contents/Resources/$(basename "$lang")/"
done
# Intents.swift as Siri, Shortcuts and Spotlight read it. Xcode does this step by itself.
LEFT_OUT=AppStore; [[ -n "$STORE" ]] && LEFT_OUT='(PhoneScreen|Updates)'
find "$PWD/Sources/AndroMac" -name '*.swift' | grep -vE "/$LEFT_OUT/" > build/intent-sources.txt
find "$(dirname "$BIN")/AndroMac.build" -name '*.swiftconstvalues' > build/intent-values.txt
xcrun appintentsmetadataprocessor --output "$APP/Contents/Resources" --module-name AndroMac \
    --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" --sdk-root "$(xcrun --show-sdk-path)" \
    --xcode-version "$(xcodebuild -version | awk 'END { print $NF }')" --platform-family macOS \
    --deployment-target 14.0 --target-triple "$(uname -m)-apple-macos14.0" --deployment-aware-processing \
    --source-file-list build/intent-sources.txt --swift-const-vals-list build/intent-values.txt \
    > build/intents.log 2>&1 || { cat build/intents.log >&2; exit 1; }
[[ -s "$APP/Contents/Resources/Metadata.appintents/extract.actionsdata" ]] || { echo "No App Intents metadata"; exit 1; }
# The spoken phrases in each language, so that Siri also understands them said a little differently.
xcrun appintentsnltrainingprocessor --infoplist-path "$PLIST" --temp-dir-path build/intent-phrases --bundle-id dev.andromac \
    --product-path "$APP/Contents/Resources" --extracted-metadata-path "$APP/Contents/Resources/Metadata.appintents" \
    --archive-ssu-assets > build/intents.log 2>&1 || { cat build/intents.log >&2; exit 1; }
# Turns Do Not Disturb on or off (DoNotDisturb.swift). Signed with `shortcuts sign --mode anyone`.
[[ -n "$STORE" ]] || cp "Resources/AndroMac Focus.shortcut" "$APP/Contents/Resources/"
# What runs on the phone while a call is on the Mac (CallVoice.swift).
if [[ -z "$STORE" ]]; then scripts/build-call-line.sh --check; cp Resources/call-line.jar "$APP/Contents/Resources/"; fi

# Share extensions are native XPC executables; Foundation supplies their entry point.
EXTENSION="$APP/Contents/PlugIns/AndroMacShare.appex"
mkdir -p "$EXTENSION/Contents/MacOS" "$EXTENSION/Contents/Resources"
OPT=(); [[ "$CONFIG" == release ]] && OPT=(-O)
swiftc "${OPT[@]+"${OPT[@]}"}" -parse-as-library -application-extension -swift-version 6 \
    -target "$(uname -m)-apple-macos14.0" -module-name AndroMacShare \
    -Xlinker -e -Xlinker _NSExtensionMain ShareExtension/ShareViewController.swift \
    -o "$EXTENSION/Contents/MacOS/AndroMacShare"
cp ShareExtension/Info.plist "$EXTENSION/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $ANDROMAC_VERSION" "$EXTENSION/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${ANDROMAC_BUILD:-1}" "$EXTENSION/Contents/Info.plist"
# The Share menu draws the icon at 16 and 32 points; the full set would add 1 MB to the extension.
rm -rf build/ShareIcon.iconset && mkdir -p build/ShareIcon.iconset
cp build/AppIcon.iconset/icon_{16x16,16x16@2x,32x32,32x32@2x}.png build/ShareIcon.iconset/
iconutil -c icns build/ShareIcon.iconset -o "$EXTENSION/Contents/Resources/AppIcon.icns"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$EXTENSION/Contents/Info.plist"
rsync -a --exclude ".*" Resources/Localization/*.lproj "$EXTENSION/Contents/Resources/"

# The battery widget shares a folder with the app through an app group, which only a copy signed by
# the team can open, so only that one carries it.
WIDGET="$APP/Contents/PlugIns/AndroMacWidget.appex"
if [[ -n "$STORE" || "${CODESIGN_IDENTITY:-}" == "Developer ID Application:"* ]]; then
    mkdir -p "$WIDGET/Contents/MacOS" "$WIDGET/Contents/Resources"
    swiftc "${OPT[@]+"${OPT[@]}"}" -parse-as-library -application-extension -swift-version 6 \
        -target "$(uname -m)-apple-macos14.0" -module-name AndroMacWidget \
        -Xlinker -e -Xlinker _NSExtensionMain WidgetExtension/PhonesWidget.swift Sources/AndroMacKit/PhoneSnapshot.swift \
        -o "$WIDGET/Contents/MacOS/AndroMacWidget"
    cp WidgetExtension/Info.plist "$WIDGET/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $ANDROMAC_VERSION" "$WIDGET/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${ANDROMAC_BUILD:-1}" "$WIDGET/Contents/Info.plist"
    cp "$EXTENSION/Contents/Resources/AppIcon.icns" "$WIDGET/Contents/Resources/"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$WIDGET/Contents/Info.plist"
    rsync -a --exclude ".*" Resources/Localization/*.lproj "$WIDGET/Contents/Resources/"
fi

# Release bundles drop local symbols (about 1 MB from scrcpy alone); crash reports still name
# exported functions. Debug builds keep them for the debugger.
if [[ "$CONFIG" == release ]]; then
    for binary in "$APP/Contents/MacOS/"* "$EXTENSION/Contents/MacOS/AndroMacShare" "$WIDGET/Contents/MacOS/"*; do
        strip -x "$binary" 2>/dev/null || true
    done
fi

# What App Store Connect reads from the app itself.
if [[ -n "$STORE" ]]; then
    /usr/libexec/PlistBuddy -c "Add :LSApplicationCategoryType string public.app-category.utilities" \
        -c "Add :CFBundleSupportedPlatforms array" -c "Add :CFBundleSupportedPlatforms:0 string MacOSX" "$PLIST"
    for part in "$EXTENSION" "$WIDGET"; do
        /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" -c "Add :CFBundleSupportedPlatforms:0 string MacOSX" \
            "$part/Contents/Info.plist" 2>/dev/null || true
    done
fi

# UserNotifications and Keychain require a signed bundle.
#
# An ad-hoc signature (`-`) produces a DIFFERENT identity on every build; macOS then treats the
# app as a new one and Keychain asks for the password every time. One persistent certificate
# keeps the designated requirement (the Keychain may still ask once per update without a
# Developer ID): `scripts/setup-macos-signing.sh --local` creates "AndroMac Self-Signed" and
# this script uses it when CODESIGN_IDENTITY is unset. CI passes its own through
# CODESIGN_IDENTITY and CODESIGN_KEYCHAIN. The first local build with it asks once to use the
# key (login password, then Always Allow); CODESIGN_IDENTITY=- signs ad-hoc instead.
SELF_SIGNED="AndroMac Self-Signed"
if [[ -z "$STORE" && -z "${CODESIGN_IDENTITY:-}" ]] && security find-certificate -c "$SELF_SIGNED" >/dev/null 2>&1; then
    CODESIGN_IDENTITY="$SELF_SIGNED"
fi
IDENTITY="${CODESIGN_IDENTITY:--}"
SIGN=(codesign --force --sign "$IDENTITY")
# Notarization needs the hardened runtime and Apple's timestamp.
if [[ "$IDENTITY" == "Developer ID Application:"* ]]; then
    SIGN+=(--options runtime --timestamp)
else
    SIGN+=(--timestamp=none)
fi
[[ -n "${CODESIGN_KEYCHAIN:-}" ]] && SIGN+=(--keychain "$CODESIGN_KEYCHAIN")
# Nested executables first: the bundle's signature seals them as they are.
for helper in "$APP/Contents/MacOS/scrcpy" "$APP/Contents/MacOS/adb" "$APP/Contents/MacOS/AndroMacBanner"; do
    [[ -f "$helper" ]] && "${SIGN[@]}" "$helper"
done
"${SIGN[@]}" --entitlements ShareExtension/entitlements.plist "$EXTENSION"
[[ -d "$WIDGET" ]] && "${SIGN[@]}" --entitlements WidgetExtension/entitlements.plist "$WIDGET"
# What Apple grants the team: the sender's icon on a notification and the keychain that never asks.
# macOS refuses to start an app that claims them without the profile, so they go in together.
APP_SIGN=("${SIGN[@]}" --identifier dev.andromac)
if [[ "$IDENTITY" == "Developer ID Application:"* ]]; then
    APP_SIGN+=(--entitlements Resources/DeveloperID.entitlements)
    cp "${CODESIGN_PROFILE:?the Developer ID provisioning profile}" "$APP/Contents/embedded.provisionprofile"
elif [[ -n "$STORE" ]]; then
    if [[ "$IDENTITY" == - ]]; then
        # For trying the sandbox here: without what only a profile may grant.
        sed -E '/application-identifier|team-identifier|keychain-access-groups|usernotifications|application-groups/d' \
            Resources/AppStore.entitlements > build/appstore/trial.entitlements
        APP_SIGN+=(--entitlements build/appstore/trial.entitlements)
    else
        APP_SIGN+=(--entitlements Resources/AppStore.entitlements)
        # Readable to everyone, or App Store Connect rejects the package (90255).
        install -m 644 "${CODESIGN_PROFILE:?the Mac App Store provisioning profile}" "$APP/Contents/embedded.provisionprofile"
    fi
fi
"${APP_SIGN[@]}" "$APP"
echo "Signed with: $IDENTITY"
[[ "$IDENTITY" == "-" ]] && echo "Note: ad-hoc signature. Answer Always Allow to the Keychain prompt."

echo "Ready: $APP"
echo "Run: open $APP"
