# Landing Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply `docs/design/landing/Landing.dc.html` (in the main repo) to the site on the `landing` branch, EN and TR, keeping SEO, Google Ads compliance pieces and the current hero work.

**Architecture:** Static site, no build step: `index.html`, `tr/index.html`, `site.css`, `site.js`, `privacy/`, `gizlilik/`, `images/`, `fonts/`. Work happens in `~/Workspace/AndroMac-landing` (worktree of the `landing` branch). The design's `{{ t.* }}` bilingual strings become literal text in each language's page.

**Tech Stack:** HTML, CSS (native nesting, `@layer`, view/scroll-driven animations where supported with fallbacks), vanilla JS. Self-hosted Schibsted Grotesk (already in `fonts/` if present; else add woff2).

**Spec:** `docs/superpowers/specs/2026-11-26-ui-redesign-design.md` (section "Landing requirements carried over")

## Global Constraints

- Keep: `<head>` SEO/OG/Twitter/JSON-LD/`hreflang`/canonical, permissions section ("What the apps ask for"), privacy links, direct DMG/APK download links, licence link, `robots.txt`, `sitemap.xml`. No sensitive-clipboard claim.
- Brand navy + mint, Schibsted Grotesk; golden-ratio scale (type 18/29/47/76 px, spacing 8/13/21/34/55/89/144, 38.2/61.8 columns, sections 144 px / 89 px mobile).
- No AI look (no purple-blue gradient, glow, emoji); copy passes `humanizer`; TR written natively.
- Live GitHub numbers (stars, total release downloads, latest version) from `api.github.com/repos/anilmetin0/AndroMac`, cached in `sessionStorage`, design values as no-JS fallback; no third-party scripts.
- Reduce Motion: scroll scene and copy animation become static.
- Lighthouse mobile SEO 100 and Accessibility 100 (current values) must hold; no horizontal overflow at 390 px.
- Publishing (`gh workflow run pages.yml`) only after the owner says yes; until then localhost.
- Use the `design-taste-frontend` skill for the build and its finish gate.

## Review Focus

1. GitHub API rate-limited/offline: numbers fall back, no "NaN"/empty badges; Task 3 tests with network blocked.
2. TR page language switch keeps the same section (`#install` etc.) when switching; Task 3.
3. 390 px with large Turkish words in the hero heading: no overflow; Task 4.
4. Reduce Motion: scroll scene shows final states; Task 4 with `prefers-reduced-motion` emulated.
5. No-JS: page fully readable, download links work; Task 4 with JS disabled.

---

### Task 1: Save current local work

- [ ] **Step 1:** In `~/Workspace/AndroMac-landing`: `git status` shows the 4 modified files; `.DS_Store` not added.
- [ ] **Step 2:** Commit them as-is: `feat(landing): hero with real proportions, copy animation and SEO copy` (they are the owner-reviewed hero/SEO work from the earlier session). Do not push.

### Task 2: Layout and styles from the design

**Files:** Modify `site.css`, `index.html`, `tr/index.html`.

- [ ] **Step 1:** Port tokens and sections from `Landing.dc.html` (nav with glass on scroll + EN/TR switch + star count, hero 38.2/61.8 with the existing real-proportion devices, stats strip, scroll story, privacy, permissions (kept), install, FAQ, closing, footer with Changelog). Text: EN from the design's `en` strings, TR from its `tr` strings, then reconcile with existing SEO copy (keep SEO headings/keywords already chosen).
- [ ] **Step 1b:** Apply the three approved Stitch ideas: stats strip in one card with large numbers; install section as three cards (Mac: DMG download button + size; Android: APK button + size; Pair: small pairing-code preview); closing CTA in a large rounded panel, centred.
- [ ] **Step 2:** Remove CSS no longer used (one clean block per section, no override stacks).
- [ ] **Step 3:** Commit `feat(landing): new layout from the Claude Design landing`.

### Task 3: Behaviour

**Files:** Modify `site.js`.

- [ ] **Step 1:** `loadStats(): Promise<{stars:number, downloads:number, version:string} | null>` — one repo call + one releases call (`per_page=100`), sum `assets[].download_count`; cache in `sessionStorage` key `andromac-stats` for 1 h; on failure return `null` and keep fallback text.
- [ ] **Step 2:** Language switch: link to the other page with the same hash.
- [ ] **Step 3:** Scroll story with `IntersectionObserver` (or CSS scroll-driven animation with JS fallback), copy animation kept; all off under reduced motion.
- [ ] **Step 4:** Test in headless Chrome (chrome-devtools MCP): stats appear; with network to api.github.com blocked, fallback text stays.
- [ ] **Step 5:** Commit `feat(landing): live GitHub stats, language switch and scroll story`.

### Task 4: Verification

- [ ] **Step 1:** Serve locally (`python3 -m http.server` on a free port; 8765 and 8791 may be taken), screenshots EN/TR at 390 and 1280, reduced motion, JS disabled.
- [ ] **Step 2:** Lighthouse mobile on `/` and `/tr/`: SEO 100, Accessibility 100, Performance reported.
- [ ] **Step 3:** `humanizer` pass on all changed copy; commit fixes `docs(landing): plainer copy`.
- [ ] **Step 4:** Report localhost URL, scores, screenshots; do not publish or push; the owner tests on localhost.
