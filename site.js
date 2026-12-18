const root = document.documentElement;
const tr = root.lang === "tr";

// Copy the Homebrew commands
for (const btn of document.querySelectorAll("[data-copy]")) {
  const label = btn.querySelector(".lbl");
  btn.addEventListener("click", async () => {
    const text = document.getElementById(btn.dataset.copy).textContent.trim();
    try {
      await navigator.clipboard.writeText(text);
      btn.classList.add("done");
      label.textContent = tr ? "Kopyalandı" : "Copied";
    } catch {
      label.textContent = tr ? "Kopyalanamadı, metni seçip kopyala" : "Copy failed, select the text";
    }
    clearTimeout(btn.t);
    btn.t = setTimeout(() => {
      btn.classList.remove("done");
      label.textContent = btn.dataset.label;
    }, 2200);
  });
}

const repo = "anilmetin0/AndroMac";

// SHA256SUMS.txt is left out of the download count: the apps fetch it on every update to check
// the download, so it is not a download of AndroMac.
const STATS_KEY = "andromac-stats";

/** @returns {Promise<{downloads: number, version: string, size: {dmg?: number, apk?: number}, nightly?: string} | null>} */
async function loadStats() {
  try {
    const cached = JSON.parse(sessionStorage.getItem(STATS_KEY));
    if (cached && Date.now() - cached.at < 36e5) return cached.data;
  } catch {}
  try {
    const response = await fetch(`https://ungh.cc/repos/${repo}/releases`);
    if (!response.ok) return null;
    const { releases } = await response.json();
    if (!Array.isArray(releases)) return null;
    let downloads = 0;
    for (const release of releases) {
      for (const asset of release.assets || []) {
        if (/\.(apk|dmg)$/.test(asset.downloadUrl)) downloads += asset.downloadCount;
      }
    }
    const stable = releases.find((r) => !r.prerelease && !r.draft && /^v?\d/.test(r.tag));
    if (!stable || !downloads) return null;
    const size = {};
    for (const asset of stable.assets || []) {
      if (asset.downloadUrl.endsWith(".dmg")) size.dmg = asset.size;
      if (asset.downloadUrl.endsWith(".apk")) size.apk = asset.size;
    }
    const nightly = releases.find((r) => r.tag === "nightly")?.name?.replace(/^AndroMac nightly\s*/i, "");
    const data = { downloads, version: stable.tag.replace(/^v/, ""), size, nightly };
    try { sessionStorage.setItem(STATS_KEY, JSON.stringify({ at: Date.now(), data })); } catch {}
    return data;
  } catch {
    return null;
  }
}

loadStats().then((stats) => {
  if (!stats) return;
  const set = (attr, text) => document.querySelectorAll("[data-" + attr + "]").forEach((el) => { el.textContent = text; });
  set("downloads", stats.downloads.toLocaleString(root.lang));
  set("version", stats.version);
  const schema = document.getElementById("app-schema");
  const app = JSON.parse(schema.textContent);
  if (app.softwareVersion !== stats.version) {
    app.softwareVersion = stats.version;
    schema.textContent = JSON.stringify(app);
  }
  const mb = (bytes) => (bytes / 1e6).toLocaleString(root.lang, { minimumFractionDigits: 1, maximumFractionDigits: 1 }) + " MB";
  document.querySelectorAll("[data-size]").forEach((el) => { const bytes = stats.size[el.dataset.size]; if (bytes) el.textContent = mb(bytes); });
  const box = document.querySelector(".nightly-name");
  if (box && stats.nightly) { box.querySelector("[data-nightly]").textContent = stats.nightly; box.hidden = false; }
});

// Keep stars independent of release data. Shared IPs can hit GitHub's rate limit.
async function refreshStars() {
  for (const url of [`https://api.github.com/repos/${repo}`, `https://img.shields.io/github/stars/${repo}.json`]) {
    try {
      const response = await fetch(url, { cache: "no-cache", signal: AbortSignal.timeout(5000) });
      if (!response.ok) continue;
      const data = await response.json();
      const stars = data.stargazers_count ?? (/^\d+$/.test(data.message) ? Number(data.message) : null);
      if (!Number.isSafeInteger(stars) || stars < 0) continue;
      for (const el of document.querySelectorAll("[data-stars]")) el.textContent = stars.toLocaleString(root.lang);
      return;
    } catch {}
  }
}

refreshStars();
let checkedAt = Date.now();
document.addEventListener("visibilitychange", () => {
  if (!document.hidden && Date.now() - checkedAt >= 60000) {
    checkedAt = Date.now();
    refreshStars();
  }
});

// The other language's link keeps the section you are reading.
const langLinks = document.querySelectorAll("a[hreflang]");
const sections = [...document.querySelectorAll("main section[id]")];
const here = () => {
  const current = sections.filter((s) => s.offsetParent && s.getBoundingClientRect().top <= innerHeight * 0.4).pop();
  return current && current.id !== "top" ? "#" + current.id : "";
};
for (const link of langLinks) {
  for (const type of ["pointerdown", "focus", "click"]) link.addEventListener(type, () => { link.hash = here(); });
}

const menu = document.querySelector(".sections-toggle");
if (menu) {
  const close = () => menu.setAttribute("aria-expanded", "false");
  matchMedia("(max-width: 900px)").addEventListener("change", close);
  menu.addEventListener("click", () => menu.setAttribute("aria-expanded", menu.getAttribute("aria-expanded") !== "true"));
  document.addEventListener("click", (e) => { if (!menu.contains(e.target)) close(); });
  document.addEventListener("focusin", (e) => { if (!e.target.closest("#sections, .sections-toggle")) close(); });
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && menu.getAttribute("aria-expanded") === "true") {
      close();
      menu.focus();
    }
  });
}

// Observe one line, reading all step positions only when an edge crosses it.
const story = document.querySelector(".story");
if (story) {
  const steps = [...story.querySelectorAll(".step")];
  const pin = story.querySelector(".story-pin");
  let line, observer;
  const select = () => {
    const i = steps.findLastIndex((s) => s.getBoundingClientRect().top <= line);
    const current = Math.max(0, i);
    if (Number(story.dataset.step) === current) return;
    story.dataset.step = current;
    steps.forEach((s, j) => (j === current ? s.setAttribute("aria-current", "step") : s.removeAttribute("aria-current")));
  };
  const watch = () => {
    observer?.disconnect();
    if (matchMedia("(max-width: 900px)").matches) {
      if (!steps[0].isConnected) return;
      steps.forEach((step, index) => {
        const preview = pin.firstElementChild.cloneNode(true);
        preview.setAttribute("aria-hidden", "true");
        preview.querySelectorAll(".screen, .clip-hit, .snote").forEach(view => {
          if (!view.classList.contains("v" + index)) view.remove();
        });
        step.removeAttribute("aria-current");
        const copy = document.createElement("div");
        copy.className = "step";
        copy.append(...step.childNodes);
        step.replaceWith(copy, preview);
      });
      return;
    }
    story.querySelectorAll(".steps div.step").forEach((copy, index) => {
      copy.nextElementSibling.remove();
      steps[index].append(...copy.childNodes);
      copy.replaceWith(steps[index]);
    });
    delete story.dataset.step;
    line = Math.round(innerHeight / 2);
    select();
    observer = new IntersectionObserver(select, { rootMargin: `-${line}px 0px ${line - innerHeight}px 0px` });
    steps.forEach((s) => observer.observe(s));
  };
  watch();
  window.addEventListener("resize", watch);
  steps.forEach((s) => s.addEventListener("click", () => {
    const r = s.getBoundingClientRect();
    window.scrollBy({ top: r.top + r.height / 2 - line });
  }));
}

// "What's new": the first versioned section of the changelog, bold leads only
const changes = document.getElementById("changes");
if (changes) {
  fetch("https://raw.githubusercontent.com/anilmetin0/AndroMac/main/" + (tr ? "CHANGELOG.tr.md" : "CHANGELOG.md"))
    .then((r) => (r.ok ? r.text() : Promise.reject()))
    .then((md) => {
      const release = md.split(/^## /m).find((s) => /^\d+\.\d+\.\d+/.test(s));
      if (!release) return;
      const [, version, date] = release.match(/^([\d.]+)(?:\s+-\s+(\d{4}-\d{2}-\d{2}))?/);
      const list = changes.querySelector(".changes");
      for (const part of release.split(/^### /m).slice(1)) {
        const title = part.slice(0, part.indexOf("\n")).trim();
        // Bullets may wrap onto indented lines; join them first
        const items = part.split(/\n- /).slice(1).map((b) => {
          const text = b.replace(/\s+/g, " ").trim();
          const bold = text.match(/^\*\*(.+?)\*\*/);
          return bold ? bold[1] : (text.match(/^.*?[.!?](?=\s|$)/)?.[0] ?? text);
        });
        if (!items.length) continue;
        const div = document.createElement("div");
        const h = document.createElement("h3");
        h.textContent = title;
        const ul = document.createElement("ul");
        for (const item of items) {
          const li = document.createElement("li");
          li.textContent = item.replace(/\*\*|`/g, "");
          ul.append(li);
        }
        div.append(h, ul);
        list.append(div);
      }
      if (!list.children.length) return;
      changes.querySelector("[data-changes-version]").textContent = version;
      if (date) {
        const d = new Date(date + "T12:00:00");
        const el = changes.querySelector(".date");
        el.textContent = (tr ? "Yayın tarihi: " : "Released ") + d.toLocaleDateString(root.lang, { day: "numeric", month: "long", year: "numeric" });
        el.hidden = false;
      }
      changes.hidden = false;
    })
    .catch(() => {});
}

// Hero: notifications reach the Mac one after another and stack above the Mac panel, newest on top, two at most;
// the run ends with the verification code on top. Copy code shows the code travelling from the
// phone to the Mac panel's clipboard row.
const notes = document.querySelector(".notes");
const motion = matchMedia("(prefers-reduced-motion: reduce)");
if (notes) {
  const codeCard = notes.querySelector(".banner").innerHTML;
  const icons = {
    chat: "M12 4C6.5 4 2 7.6 2 12c0 2.2 1.1 4.2 3 5.6L4 21l4.2-2.1c1.2.4 2.5.6 3.8.6 5.5 0 10-3.6 10-8S17.5 4 12 4z",
    file: "M6 2h8l5 5v13a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2zm7 1.5V8h4.5z",
    clip: "M9 2h6a1 1 0 0 1 1 1v1h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2V3a1 1 0 0 1 1-1zm0 2v2h6V4z",
    call: "M6.6 10.8a15 15 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25 11.4 11.4 0 0 0 3.6.57 1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.45.57 3.6a1 1 0 0 1-.25 1z",
  };
  const items = tr ? [
    ["chat", "#3b82f6", "Mesajlar", "Ayşe", "Akşam 8'de görüşelim mi?"],
    ["file", "#f59e0b", "AndroMac", "Dosya geldi", "IMG_2048.jpg İndirilenler'e kaydedildi"],
    ["clip", "#14b8a6", "Pano", "Telefondan kopyalandı", "Mac'te yapıştırmaya hazır"],
    ["call", "#22c55e", "Telefon", "Gelen arama", "Annem arıyor"],
  ] : [
    ["chat", "#3b82f6", "Messages", "Sam", "Still on for 8 tonight?"],
    ["file", "#f59e0b", "AndroMac", "File received", "IMG_2048.jpg saved to Downloads"],
    ["clip", "#14b8a6", "Clipboard", "Copied on your phone", "Ready to paste on the Mac"],
    ["call", "#22c55e", "Phone", "Incoming call", "Mum is calling"],
  ];
  const esc = (s) => s.replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[c]);
  const html = ([icon, colour, app, title, body]) =>
    `<span class="app" aria-hidden="true" style="background:${colour}"><svg viewBox="0 0 24 24" fill="#fff"><path d="${icons[icon]}"/></svg></span>`
    + `<span><span class="meta"><b>${esc(app)}</b><span>${tr ? "şimdi" : "now"}</span></span><b>${esc(title)}</b><br>${esc(body)}</span>`;
  const max = () => (matchMedia("(max-width: 600px)").matches ? 1 : 2);
  const push = (inner) => {
    const before = new Map([...notes.children].map((el) => [el, el.getBoundingClientRect().top]));
    const card = document.createElement("div");
    card.className = "banner"; card.innerHTML = inner;
    notes.prepend(card);
    const cards = [...notes.children];
    cards.forEach((el, i) => { el.dataset.depth = i; });
    const shifts = cards.slice(1).map((el) => [el, before.get(el) - el.getBoundingClientRect().top]);
    for (const [el, dy] of shifts) {
      if (dy) el.animate([{ transform: `translateY(${dy}px)` }, { transform: "none" }], { duration: 450, easing: "ease-in-out" });
    }
    card.animate([{ opacity: 0, transform: "translateY(-14px) scale(.96)" }, { opacity: 1, transform: "none" }], { duration: 500, easing: "cubic-bezier(.16, 1, .3, 1)" });
    for (const old of cards.slice(max())) {
      old.inert = true;
      old.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300 }).finished.then(() => old.remove());
    }
  };
  const stage = notes.closest(".stage");
  let step = 0, timer;
  const next = () => {
    if (document.hidden || notes.matches(":hover, :focus-within")) {
      timer = setTimeout(next, 1000);
    } else if (step < items.length) {
      push(html(items[step++]));
      timer = setTimeout(next, 2600);
    } else push(codeCard);
  };
  const syncMotion = () => {
    clearTimeout(timer);
    if (motion.matches) {
      for (const el of stage.querySelectorAll(".banner, .fly, .landed")) {
        for (const animation of el.getAnimations()) animation.finish();
      }
      if (!notes.querySelector(".banner:first-child .code")) {
        notes.innerHTML = `<div class="banner">${codeCard}</div>`;
      }
      step = 0;
    } else timer = setTimeout(next, 4000);
    notes.firstElementChild.dataset.depth = 0;
  };
  motion.addEventListener("change", syncMotion);
  syncMotion();

  notes.addEventListener("click", (e) => {
    const btn = e.target.closest(".code");
    if (!btn || btn.hasAttribute("aria-disabled")) return;
    btn.setAttribute("aria-disabled", "true");
    const label = btn.textContent;
    // Keep the pill's width so the shorter "Copied" does not shift the card.
    btn.style.minWidth = `${btn.offsetWidth}px`;
    btn.textContent = tr ? "Kopyalandı" : "Copied";
    const box = stage.getBoundingClientRect();
    const at = (el) => { const r = el.getBoundingClientRect(); return { x: r.left - box.left, y: r.top - box.top, w: r.width, h: r.height }; };
    const phone = at(stage.querySelector(".phone"));
    const panel = at(stage.querySelector(".panel"));
    // Spots in the 660 x 1390 panel screenshot: the first clipboard row and the "3" beside its title.
    const spot = (x, y, w, h) => ({ x: panel.x + panel.w * x / 660, y: panel.y + panel.h * y / 1390, w: panel.w * w / 660, h: panel.h * h / 1390 });
    const row = spot(24, 716, 612, 52);
    const count = spot(157, 668, 24, 32);
    const px = panel.w / 660;
    const chip = document.createElement("span");
    chip.className = "fly"; chip.setAttribute("aria-hidden", "true"); chip.textContent = "123456";
    const landed = document.createElement("span");
    landed.className = "landed"; landed.setAttribute("aria-hidden", "true");
    landed.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6"><rect x="7" y="2.5" width="10" height="19" rx="2.2"/></svg><span class="txt">123456</span><span class="ago">${tr ? "şimdi" : "now"}</span>`;
    Object.assign(landed.style, { left: `${row.x}px`, top: `${row.y}px`, width: `${row.w}px`, height: `${row.h}px`, fontSize: `${22 * px}px` });
    const bump = document.createElement("span");
    bump.className = "bump"; bump.setAttribute("aria-hidden", "true"); bump.textContent = "4";
    Object.assign(bump.style, { left: `${count.x}px`, top: `${count.y}px`, width: `${count.w}px`, height: `${count.h}px`, fontSize: `${24 * px}px` });
    const finish = () => {
      chip.remove(); stage.append(landed, bump);
      setTimeout(() => {
        const done = () => { landed.remove(); bump.remove(); btn.textContent = label; btn.style.minWidth = ""; btn.removeAttribute("aria-disabled"); };
        if (motion.matches) return done();
        Promise.all([landed, bump].map((el) => el.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300, easing: "ease-in-out" }).finished)).then(done);
      }, 2400);
    };
    if (motion.matches) return finish();
    stage.append(chip);
    const from = { x: phone.x + phone.w / 2, y: phone.y + phone.h * 0.14 };
    const to = { x: row.x + row.w * 0.2, y: row.y + row.h / 2 };
    const mid = { x: (from.x + to.x) / 2, y: Math.min(from.y, to.y) - 60 };
    chip.animate([
      { transform: `translate(${from.x}px, ${from.y}px) translate(-50%, -50%) scale(.6)`, opacity: 0 },
      { transform: `translate(${from.x}px, ${from.y}px) translate(-50%, -50%) scale(1)`, opacity: 1, offset: .15 },
      { transform: `translate(${mid.x}px, ${mid.y}px) translate(-50%, -50%) scale(1.05)`, offset: .55 },
      { transform: `translate(${to.x}px, ${to.y}px) translate(-50%, -50%) scale(.8)`, opacity: .9 },
    ], { duration: 1000, easing: "cubic-bezier(.45, 0, .2, 1)" }).finished.then(finish);
  });
}
