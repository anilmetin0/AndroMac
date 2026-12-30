// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import dev.andromac.core.Version
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.URI
import java.util.Locale
import javax.net.ssl.HttpsURLConnection

/**
 * Finds the newest AndroMac release on GitHub.
 *
 * This is the ONLY code in the app that talks to anything beyond the local network, and it runs
 * solely when the user turned it on and opens the app — no timer, no background job
 * (docs/ENERGY.md rule 1). One HTTPS GET to api.github.com per check (`releases/latest`, or
 * `releases?per_page=10` on the beta channel); the request carries the app version in the
 * User-Agent and nothing else.
 *
 * A stable release per version (tag `v1.0.0`, title `AndroMac 1.0.0`) is marked latest. What
 * comes before it is a beta (tag `beta`, re-created each time, title `AndroMac 2.0.0 Beta 570`), a
 * prerelease. Every body ends with the install line and a hidden `<!-- Build 212 · commit
 * fd7d47a -->`, which is where the build number is read. What "newer" means is [isNewer].
 *
 * Plain JVM code (no Android API) so the vectors module can unit-test the parsing and the
 * newer-rule with a fake [Fetch].
 */
object UpdateCheck {

    const val REPO = "anilmetin0/AndroMac"

    /** What local builds report as their commit; they cannot be compared to a release. */
    const val LOCAL_COMMIT = "local"

    /** How often to ask, in days. Once a day is plenty and stays far below GitHub's unauthenticated rate limit. */
    val EVERY = listOf(1, 7, 30)

    /** A clock set back leaves the last check in the future; that counts as due. */
    fun due(last: Long, now: Long, days: Int) = last > now || now - last >= days * 86_400_000L

    private const val API = "https://api.github.com/repos/$REPO/releases"
    private const val TIMEOUT_MS = 10_000
    private const val MAX_BODY = 1024 * 1024
    private const val HOUR_MS = 3_600_000L
    /** 20 000 characters: a long changelog is a few thousand. */
    const val MAX_NOTES = 40_000
    private val COMMIT = Regex("""\(([0-9a-fA-F]{7,40})\)""")
    private val FOOTER_BUILD = Regex("""Build (\d{1,9}) · commit""")
    private val BASE_VERSION = Regex("""· version (\d{1,6}\.\d{1,6}\.\d{1,6}) -->""")
    private val BETA_TAG = Regex("""^beta-(\d{1,9})-""")

    /** One published file of a release: what the in-app updater downloads. */
    data class Asset(val name: String, val url: String, val size: Long)

    data class Release(
        val version: Version,
        val commit: String?,
        val url: String,
        val assets: List<Asset> = emptyList(),
        /** The CI run that built it, from the body's footer or a `beta-N-sha` tag; null if neither says. */
        val build: Int? = null,
        /** A beta: a prerelease, never marked latest. */
        val prerelease: Boolean = false,
        /** The release body, at most [MAX_NOTES] characters. [notes] cleans it for display. */
        val body: String = "",
    ) {
        /**
         * `1.0.0 (fd7d47a)`, `beta 212 (fd7d47a)`, or just `1.0.0` when no commit is known. A
         * version has many betas, so their number is their name.
         */
        val label: String get() {
            val base = if (prerelease) "beta ${build ?: "?"}" else version.toString()
            return if (commit == null) base else "$base ($commit)"
        }

        /**
         * The Android build of this release: `AndroMac-<version>-android.apk`, or
         * `AndroMac-beta-android.apk` for a beta. One APK for every ABI: there is no native code.
         */
        val apk: Asset? get() = assets.firstOrNull { it.name.startsWith("AndroMac-") && it.name.endsWith("-android.apk") }

        /** The checksum file every release publishes. The updater refuses to install without it. */
        val checksums: Asset? get() = assets.firstOrNull { it.name == "SHA256SUMS.txt" }
    }

    /** Where the install stands, as [Updater] publishes it. Plain data, so [action] can be tested. */
    sealed interface Step {
        data object Idle : Step
        /** Whole percent received; null while the size is unknown. */
        data class Downloading(val percent: Int?) : Step
        data object Verifying : Step
        /** Downloaded and verified; installs once the user leaves the app. */
        data object Ready : Step
        /** Committed: installing, or the system's confirmation is on screen. */
        data object Installing : Step
        /** The system wants a confirmation while no screen was open: Install or the notification shows it. */
        data object Confirm : Step
        data class Failed(val problem: Problem) : Step
    }

    /** Why an install stopped, each with its own one-line message. */
    enum class Problem { NETWORK, CHECKSUM, NO_ASSET, CANCELLED, CONFLICT, STORAGE, INSTALL }

    /** What the one button of the Updates screen does. */
    enum class Action { CHECK, WAIT, OPEN_PAGE, DOWNLOAD, INSTALL, RETRY }

    /**
     * The button for this moment: check while nothing newer is known, download and install once
     * something is, install what is downloaded, retry what failed, and nothing while work runs.
     * A release without an APK or checksum file can only be opened in the browser.
     */
    fun action(checking: Boolean, newer: Release?, step: Step): Action = when {
        checking -> Action.WAIT
        newer == null -> Action.CHECK
        newer.apk == null || newer.checksums == null -> Action.OPEN_PAGE
        step == Step.Ready || step == Step.Confirm -> Action.INSTALL
        step is Step.Failed -> Action.RETRY
        step == Step.Idle -> Action.DOWNLOAD
        else -> Action.WAIT
    }

    /** Whole percent of [total] bytes, null when the size is unknown. */
    fun percent(read: Long, total: Long): Int? = if (total <= 0) null else (read * 100 / total).toInt().coerceIn(0, 100)

    /**
     * The SHA-256 that `SHA256SUMS.txt` lists for [name], lowercased; null when there is no line
     * for it or the line is not a hash. `sha256sum` marks binary mode with a leading `*`. The name
     * must match exactly: a suffix match would let `evil-AndroMac-1.0.0-android.apk` stand in for ours.
     */
    fun checksum(sums: String, name: String): String? {
        for (line in sums.lineSequence()) {
            val parts = line.trim().split(Regex("\\s+"))
            if (parts.size < 2 || parts.last().removePrefix("*") != name) continue
            val hash = parts[0].lowercase()
            return hash.takeIf { it.length == 64 && it.all { c -> c in '0'..'9' || c in 'a'..'f' } }
        }
        return null
    }

    /** Returns the response body, null for 404, throws for anything else. */
    fun interface Fetch { fun get(url: String): String? }

    /** GitHub turned the request away for now (rate limit), as opposed to no connection. */
    class Busy : IOException("GitHub rate limit")

    /**
     * The release to offer when it [isNewer] than the running build, or null when up to date.
     * Stable reads `releases/latest`, which never returns a prerelease; beta reads the last ten
     * releases and takes the newest ([newestBuild]).
     */
    fun newest(current: Version, currentBuild: Int, currentCommit: String?, beta: Boolean, fetch: Fetch): Release? {
        val release = if (beta) fetch.get("$API?per_page=10")?.let { newestBuild(parseList(it)) }
        else fetch.get("$API/latest")?.let(::parse)
        return release?.takeIf { isNewer(it, current, currentBuild, currentCommit, beta) }
    }

    /**
     * Stable: a greater version, or the same version with a greater build. Never a lower build,
     * so a beta user who switches back to stable is not "updated" to an older build of the same
     * version. Beta: a greater build whose version is not lower. A local build (commit "local" or
     * unknown) has a meaningless build number, so only a greater version counts for it; the same
     * goes for a release without a build number.
     */
    fun isNewer(release: Release, current: Version, currentBuild: Int, currentCommit: String?, beta: Boolean = false): Boolean {
        val theirs = release.build
        if (currentCommit.isNullOrEmpty() || currentCommit == LOCAL_COMMIT || theirs == null) return release.version > current
        if (beta) return theirs > currentBuild && release.version >= current
        return release.version > current || (release.version == current && theirs > currentBuild)
    }

    /**
     * The beta channel's pick, beta or stable: the highest version and of that the highest build. A fix of the last
     * version that is built after a beta of the next one does not hide it.
     */
    fun newestBuild(releases: List<Release>): Release? =
        releases.filter { it.build != null }.maxWithOrNull(compareBy({ it.version }, { it.build }))

    /** One GitHub release object → [Release]; null when it carries no version or points elsewhere. */
    fun parse(json: String): Release? = parse(JSONObject(json))

    /** The array `releases?per_page=N` returns, keeping the entries [parse] accepts. */
    fun parseList(json: String): List<Release> {
        val array = JSONArray(json)
        return (0 until array.length()).mapNotNull { i -> array.optJSONObject(i)?.let(::parse) }
    }

    private fun parse(o: JSONObject): Release? {
        // The link is opened in the browser: only ever a page of this repository, whatever the
        // response says.
        val url = o.optString("html_url")
        if (!url.startsWith("https://github.com/$REPO/")) return null
        val name = o.optString("name")
        val tag = o.optString("tag_name")
        val body = o.optString("body")
        // A beta's title has no version; the hidden line at the end of its body carries the
        // version it builds on (`<!-- Build 67 · commit 0964ea0 · version 1.2.0 -->`).
        val version = Version.find(tag) ?: Version.find(name) ?: baseVersion(body) ?: return null
        return Release(
            version, commitOf(o.optString("target_commitish")) ?: COMMIT.find(name)?.groupValues?.get(1), url,
            assets(o), build(body, tag), o.optBoolean("prerelease", false), body.take(MAX_NOTES),
        )
    }

    /** The version a beta builds on, from the hidden line its body ends with. */
    fun baseVersion(body: String): Version? =
        BASE_VERSION.findAll(body.takeLast(2000)).lastOrNull()?.groupValues?.get(1)?.let(Version::find)

    /** The footer every body ends with (`Build 212 · commit fd7d47a`), else a `beta-212-sha` tag. */
    fun build(body: String, tag: String): Int? =
        (FOOTER_BUILD.findAll(body.takeLast(2000)).lastOrNull() ?: BETA_TAG.find(tag))?.groupValues?.get(1)?.toIntOrNull()

    /**
     * The body as the update dialog shows it: Markdown, without the HTML the release page uses
     * (`<details>`, `<summary>`, the `<sub>` footer) or the install links. The body has the
     * English notes, those of another language folded in `<details>` under its own name
     * ("Türkçe"), then "Changes in this build". English drops the folded blocks; a language drops
     * what comes before its own, and falls back to English when it has none. Mirrors
     * `Release.notes(language:)` on the Mac.
     */
    fun notes(body: String, language: Locale): String {
        val name = language.getDisplayLanguage(language)
        val english = ArrayList<String>()
        val folded = ArrayList<String>()
        var inside = false
        var own = false
        var seen = false
        for (raw in body.take(MAX_NOTES).split('\n')) {
            val t = raw.trim()
            if (t.startsWith("<details")) { inside = true; own = false }
            if (inside && "<summary" in t && t.contains(name, ignoreCase = true)) { own = true; seen = true }
            when {
                t.startsWith("</details") -> { inside = false; continue }
                t.startsWith("<details") || t.startsWith("<summary") || t.startsWith("<sub>") ||
                    t.startsWith("**Install:**") || t.startsWith("**Kurulum:**") -> continue
            }
            val line = if (t.isEmpty()) "" else raw.trimEnd('\r').replace(TAG, "")
            if (!inside) english += line
            if (seen && (own || !inside)) folded += line
        }
        // Runs of blank lines collapse into one, and none at either end.
        val out = ArrayList<String>()
        for (line in if (seen) folded else english) {
            if (line.isEmpty() && (out.lastOrNull()?.isEmpty() != false)) continue
            out += line
        }
        while (out.lastOrNull()?.isEmpty() == true) out.removeAt(out.lastIndex)
        return out.joinToString("\n")
    }

    /** One line of Markdown as plain text: `**bold**`, `` `code` `` and `[text](url)` keep only their text. */
    fun inline(text: String): String =
        text.replace(LINK, "$1").replace(EMPHASIS, "$2").replace(CODE, "$1")

    private val TAG = Regex("""</?[a-zA-Z][^<>]{0,40}>""")
    private val LINK = Regex("""\[([^\]]{1,200})]\([^)\s]{1,500}\)""")
    private val EMPHASIS = Regex("""(\*\*|__)(.{1,500}?)\1""")
    private val CODE = Regex("""`([^`]{1,500})`""")

    /** The short form of the tag's target when it is a commit hash; a branch name gives null. */
    private fun commitOf(target: String): String? =
        if (target.length >= 7 && target.all { it.isDigit() || it.lowercaseChar() in 'a'..'f' })
            target.substring(0, 7).lowercase() else null

    /**
     * The downloadable files, keeping only what GitHub itself serves from this repository: an asset
     * URL pointing anywhere else is not something the app will fetch, whatever the response says.
     */
    private fun assets(release: JSONObject): List<Asset> {
        val array = release.optJSONArray("assets") ?: return emptyList()
        val out = ArrayList<Asset>(array.length())
        for (i in 0 until array.length()) {
            val a = array.optJSONObject(i) ?: continue
            val name = a.optString("name")
            val url = a.optString("browser_download_url")
            if (name.isEmpty() || '/' in name) continue
            if (!url.startsWith("https://github.com/$REPO/releases/download/")) continue
            out.add(Asset(name, url, a.optLong("size", 0)))
        }
        return out
    }

    /** Runs [newest] off the calling thread; [done] is invoked on that worker thread. */
    fun checkAsync(current: Version, currentBuild: Int, currentCommit: String?, beta: Boolean,
                   done: (Result<Release?>) -> Unit) {
        val fetch = Fetch { url -> https(url, "AndroMac/$current") }
        Thread({ done(runCatching { newest(current, currentBuild, currentCommit, beta, fetch) }) }, "andromac-update")
            .apply { isDaemon = true }
            .start()
    }

    /** Until then GitHub is asked nothing, by hand or on its own. */
    @Volatile
    private var pausedUntil = 0L

    /**
     * How long to ask nothing more once GitHub refused: it names the moment in `Retry-After` or
     * `X-RateLimit-Reset`, else a minute is the least it asks for. Never past the hour the limit
     * counts in, which a wrong clock here could make of the second one. Mirrors `GitHubLimit` on the Mac.
     */
    fun pause(remaining: String?, reset: String?, retryAfter: String?, now: Long): Long =
        (retryAfter?.toIntOrNull()?.times(1000L)
            ?: reset?.takeIf { remaining == "0" }?.toIntOrNull()?.let { it * 1000L - now }
            ?: 0L).coerceIn(60_000L, HOUR_MS)

    private fun https(url: String, userAgent: String): String? {
        // Further away than an hour, the clock was set back.
        if (pausedUntil - System.currentTimeMillis() in 0..HOUR_MS) throw Busy()
        val conn = URI(url).toURL().openConnection() as HttpsURLConnection
        conn.connectTimeout = TIMEOUT_MS
        conn.readTimeout = TIMEOUT_MS
        conn.setRequestProperty("Accept", "application/vnd.github+json")
        conn.setRequestProperty("X-GitHub-Api-Version", "2022-11-28")
        conn.setRequestProperty("User-Agent", userAgent)
        try {
            when (val code = conn.responseCode) {
                404 -> return null
                200 -> Unit
                // GitHub allows 60 unsigned requests an hour per address, shared by every device
                // on the network: past that it answers 403 or 429, which is not a dead connection.
                403, 429 -> {
                    val now = System.currentTimeMillis()
                    pausedUntil = now + pause(
                        conn.getHeaderField("x-ratelimit-remaining"), conn.getHeaderField("x-ratelimit-reset"),
                        conn.getHeaderField("retry-after"), now,
                    )
                    throw Busy()
                }
                else -> throw IOException("HTTP $code")
            }
            // Bounded read: the response is trusted for its content, not for its size.
            val out = ByteArrayOutputStream()
            val buf = ByteArray(8192)
            conn.inputStream.use { input ->
                while (out.size() < MAX_BODY) {
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                }
            }
            return out.toString("UTF-8")
        } finally {
            conn.disconnect()
        }
    }
}
