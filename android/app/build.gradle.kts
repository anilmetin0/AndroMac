// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Version, build number and commit come from CI (.github/workflows/build.yml).
// Local builds are "<VERSION>" (the VERSION file) / build 1 / commit "local".
val andromacVersion = (project.findProperty("andromacVersion") as String?) ?: rootDir.resolveSibling("VERSION").readText().trim()
val andromacBuild = (project.findProperty("andromacBuild") as String?)?.toIntOrNull() ?: 1
val andromacCommit = (project.findProperty("andromacCommit") as String?) ?: "local"
// -Pplay builds for Google Play, without what its rules forbid (src/play/AndroidManifest.xml).
val play = project.hasProperty("play")

android {
    namespace = "dev.andromac"
    // Compose 1.13 needs the 37.1 APIs or newer; the app still targets 37.
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    buildToolsVersion = "37.0.0"

    defaultConfig {
        applicationId = "dev.andromac"
        minSdk = 29          // Android 10. NsdManager + FGS types + modern crypto.
        targetSdk = 37
        versionCode = andromacBuild
        versionName = andromacVersion
        resValue("string", "build_commit", andromacCommit)
        buildConfigField("boolean", "FROM_PLAY", play.toString())
        // 32-bit x86 has no phones, x86_64 only Chromebooks from Play.
        ndk { abiFilters += if (play) listOf("arm64-v8a", "armeabi-v7a", "x86_64") else listOf("arm64-v8a", "armeabi-v7a") }
    }

    // Every values-<code>/strings.xml is a language of the app: Android's language picker lists them, and
    // the libraries' other languages stay out. With those in, a phone set to German and then Turkish got
    // English, because the APK had some German.
    androidResources {
        generateLocaleConfig = true
        localeFilters += "en"
        localeFilters += file("src/main/res").listFiles { it.name.startsWith("values-") && it.resolve("strings.xml").exists() }!!
            .map { it.name.removePrefix("values-") }
    }
    // Google Play would send only the phone's languages, and AndroMac's own can be another one.
    bundle { language { enableSplit = false } }

    if (play) sourceSets.getByName("release").manifest.srcFile("src/play/AndroidManifest.xml")

    // Permanent signing key from environment variables (CI secrets or the output of
    // scripts/setup-android-signing.sh). Without it the release build is signed with the
    // debug key: still installable, but updates across versions need a permanent key.
    signingConfigs {
        System.getenv("ANDROID_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }?.let { path ->
            create("release") {
                storeFile = file(path)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
        debug { applicationIdSuffix = ".debug" }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }

    // androidx.core arrives with Compose; the KTX hints would rewrite core/ and feature/, which stay as they are.
    // A language may ship unfinished; scripts/translations.py keeps Turkish complete.
    lint { disable += setOf("UseKtx", "MissingTranslation") }

    packaging {
        // iroh's and JNA's libraries for desktop systems, which come along in their jars.
        resources.excludes += listOf("darwin-*/**", "linux-*/**", "win32-*/**", "com/sun/jna/**/*.{so,dll,jnilib,a}")
        // Texts of a certificate checker AndroMac does not use.
        resources.excludes += "org/bouncycastle/x509/**"
        // iroh is 5 MB for each processor. Phones with a 64-bit one get it, on the rest AndroMac works
        // without remote access (net/Remote.kt). The small libraries stay, or it would not install there.
        jniLibs.excludes += listOf("lib/armeabi-v7a/libiroh_ffi.so", "lib/x86_64/libiroh_ffi.so")
        // Compressed in the APK: a download from GitHub is a third of the size. Play compresses its own.
        jniLibs.useLegacyPackaging = !play
        dex.useLegacyPackaging = !play
    }

    buildFeatures {
        resValues = true
        buildConfig = true
        compose = true
    }
}

// The APK carries the license, the notice and those of the AndroidX and Kotlin libraries in it, as
// the Mac app does in Contents/Resources/Licenses.
abstract class LicenseAssets : DefaultTask() {
    @get:InputFiles abstract val texts: ConfigurableFileCollection
    @get:InputFiles abstract val pictures: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun copy() {
        texts.forEach { it.copyTo(output.file("licenses/${it.nameWithoutExtension}.txt").get().asFile, overwrite = true) }
        pictures.forEach { it.copyTo(output.file("changes/${it.name}").get().asFile, overwrite = true) }
    }
}

val changelogs = rootDir.parentFile.listFiles { it.name.startsWith("CHANGELOG") }!!.toList()
val licenseAssets = tasks.register<LicenseAssets>("licenseAssets") {
    texts.from(
        rootDir.resolveSibling("LICENSE"), rootDir.resolveSibling("NOTICE"),
        listOf("THIRD-PARTY-NOTICES.md", "THIRD-PARTY-IROH.txt", "Apache-2.0.txt").map { rootDir.resolveSibling("licenses/$it") },
        // For the Changes page.
        changelogs,
    )
    // The pictures it shows, so that nothing is fetched for them.
    pictures.from(changelogs.flatMap { Regex("""/docs/images/([\w-]+\.webp)\)""").findAll(it.readText()).map { m -> m.groupValues[1] } }.distinct()
        .map { rootDir.resolveSibling("docs/images/$it") })
}
androidComponents.onVariants { it.sources.assets?.addGeneratedSourceDirectory(licenseAssets, LicenseAssets::output) }

// Only the screens use Compose (activity-compose, Material 3); org.json, javax.crypto and
// NsdManager ship with the platform, so the link, features and receivers need only the last two.
dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.activity:activity-compose:1.13.1")
    debugImplementation("androidx.compose.ui:ui-tooling")
    // Reaching the Mac from another network without a VPN (net/Remote.kt).
    implementation("computer.iroh:iroh-android:2.0.0")
    // ML-KEM for the handshake (core/Crypto.kt). R8 leaves about a dozen of its classes in.
    implementation("org.bouncycastle:bcprov-jdk18on:1.87")
}
