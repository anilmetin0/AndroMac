// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Proof of crypto compatibility: compiles the app module's Crypto.kt on a plain JVM and
// prints the same vectors. Crypto.kt deliberately uses no Android API, which is what makes
// this possible. The same trick gives the app's Android-free logic a plain JVM test suite
// (src/test): `./gradlew :vectors:test`.
plugins {
    id("org.jetbrains.kotlin.jvm")
    application
}

kotlin { jvmToolchain(25) }

sourceSets["main"].java.srcDirs("src/main/kotlin", "../app/src/main/kotlin")

kotlin {
    sourceSets["main"].kotlin.setSrcDirs(listOf("src/main/kotlin", "../app/src/main/kotlin"))
    sourceSets["main"].kotlin.include(
        "dev/andromac/vectors/**",
        "dev/andromac/core/Crypto.kt",
        // For the handshake test. These three files deliberately use no Android API.
        "dev/andromac/core/Session.kt",
        "dev/andromac/core/Protocol.kt",
        // Live activities: what counts as a change, and how often one is sent.
        "dev/andromac/core/LiveActivity.kt",
        // Which of a chat's messages are still unread.
        "dev/andromac/core/Conversation.kt",
        // The corner of cards and buttons.
        "dev/andromac/core/ContinuousCorner.kt",
        // Which signs of a copy are worth reading the clipboard for.
        "dev/andromac/core/CopySignals.kt",
        // Which device's change to a shared switch counts.
        "dev/andromac/core/SharedSetting.kt",
        // The trackpad's gesture rules.
        "dev/andromac/core/TouchPad.kt",
        // Notification picture rules: size, format choice, change detection.
        "dev/andromac/core/NotificationImage.kt",
        // Receiver-side file name rules (PROTOCOL §5), pure Kotlin.
        "dev/andromac/core/FileNames.kt",
        // Unit-tested here: version ordering and the release lookup, both Android-free.
        "dev/andromac/core/Version.kt",
        "dev/andromac/core/NetworkInfo.kt",
        "dev/andromac/feature/UpdateCheck.kt",
        // The in-memory clipboard history: bounded, newest first.
        "dev/andromac/feature/ClipHistory.kt",
        // The excerpt the share-sheet confirmation shows.
        "dev/andromac/feature/SharePreview.kt",
        // Which discovered Mac to dial, and "key changed" versus "somebody else's Mac".
        "dev/andromac/core/MacPick.kt",
        "dev/andromac/core/ReconnectPolicy.kt",
        // What the ringer goes back to after a call on the Mac.
        "dev/andromac/core/RingerLoan.kt",
        // Messages: what the Mac may send, and the limits on what goes back.
        "dev/andromac/core/CallBook.kt",
        "dev/andromac/core/Sms.kt",
        // What the home screen widget shows at which size.
        "dev/andromac/core/WidgetSize.kt",
        // What is taken out of a problem report.
        "dev/andromac/core/ProblemReport.kt",
        "dev/andromac/core/LogFile.kt",
    )
}

dependencies {
    // Session.kt uses org.json; it ships with the Android platform but not with a plain JVM.
    implementation("org.json:json:20261213")
    implementation("org.bouncycastle:bcprov-jdk18on:1.87")
    testImplementation(kotlin("test"))
}

tasks.test { useJUnitPlatform() }

application { mainClass.set("dev.andromac.vectors.MainKt") }

tasks.named<JavaExec>("run") { standardOutput = System.out }
