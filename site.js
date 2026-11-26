const root = document.documentElement;
const tr = root.lang === "tr";

// Scroll reveals. The inline script in <head> adds .rv; this marks that the observer took over.
const targets = document.querySelectorAll("[data-reveal]");
if (root.classList.contains("rv")) {
  root.dataset.revealReady = "1";
  for (const group of document.querySelectorAll("[data-stagger]")) {
    group.querySelectorAll(":scope > [data-reveal]").forEach((el, i) => el.style.setProperty("--i", i));
  }
  const io = new IntersectionObserver((entries) => {
    for (const e of entries) {
      if (!e.isIntersecting) continue;
      e.target.classList.add("in");
      io.unobserve(e.target);
    }
  }, { rootMargin: "0px 0px -8% 0px", threshold: 0.12 });
  targets.forEach((el) => io.observe(el));
}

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

// Downloads are served from this site; only the version number comes from GitHub
fetch("https://api.github.com/repos/anilmetin0/AndroMac/releases/latest")
  .then((r) => (r.ok ? r.json() : Promise.reject()))
  .then((release) => {
    const version = release.tag_name.replace(/^v/, "");
    for (const el of document.querySelectorAll("[data-version]")) el.textContent = version;
  })
  .catch(() => {});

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

// APK and DMG downloads across every release, updates included. SHA256SUMS.txt is left out:
// the apps fetch it on every update to check the download, so it is not a download of AndroMac.
// One request: there are far fewer than 100 releases. Keep the releases link usable without it.
fetch("https://api.github.com/repos/anilmetin0/AndroMac/releases?per_page=100")
  .then((r) => (r.ok ? r.json() : Promise.reject()))
  .then((releases) => {
    if (!Array.isArray(releases)) return;
    let total = 0;
    for (const release of releases) {
      for (const asset of release.assets || []) {
        if (/\.(apk|dmg)$/.test(asset.name)) total += asset.download_count;
      }
    }
    if (!total) return;
    for (const el of document.querySelectorAll("[data-downloads]")) {
      el.textContent = total.toLocaleString(document.documentElement.lang || undefined) + " ";
    }
  })
  .catch(() => {});

// Star count next to the GitHub link; the link works without it.
// Shields caches the count without using the visitor's anonymous GitHub API quota.
fetch("https://img.shields.io/github/stars/anilmetin0/AndroMac.json")
  .then((r) => (r.ok ? r.json() : Promise.reject()))
  .then((badge) => {
    const box = document.querySelector(".stars");
    if (!box || typeof badge.message !== "string" || !/^\d+(?:[.,]\d+)?[kMGTB]?$/.test(badge.message)) return;
    box.querySelector("[data-stars]").textContent = badge.message;
    box.hidden = false;
  })
  .catch(() => {});

// Theme switch; the choice is remembered, otherwise the system setting applies.
document.querySelector(".theme")?.addEventListener("click", () => {
  const next = root.dataset.theme === "dark" ? "light" : "dark";
  root.dataset.theme = next;
  try { localStorage.setItem("theme", next); } catch {}
});

// Name of the current nightly build inside the nightly panel.
fetch("https://api.github.com/repos/anilmetin0/AndroMac/releases/tags/nightly")
  .then((r) => (r.ok ? r.json() : Promise.reject()))
  .then((release) => {
    const box = document.querySelector(".nightly-name");
    const name = release.name?.replace(/^AndroMac nightly\s*/i, "");
    if (!box || !name) return;
    box.querySelector("[data-nightly]").textContent = name;
    box.hidden = false;
  })
  .catch(() => {});

// Hero: notifications reach the Mac one after another and stack above the Mac panel, newest on top, two at most;
// the run ends with the verification code on top. Copy code shows the code travelling from the
// phone to the Mac panel's clipboard row.
const notes = document.querySelector(".notes");
const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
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
    [...notes.children].forEach((el, i) => {
      el.dataset.depth = i;
      if (before.has(el)) {
        const dy = before.get(el) - el.getBoundingClientRect().top;
        if (dy) el.animate([{ transform: `translateY(${dy}px)` }, { transform: "none" }], { duration: 450, easing: "cubic-bezier(.2, .75, .2, 1)" });
      }
    });
    card.animate([{ opacity: 0, transform: "translateY(-14px) scale(.96)" }, { opacity: 1, transform: "none" }], { duration: 500, easing: "cubic-bezier(.16, 1, .3, 1)" });
    for (const old of [...notes.children].slice(max())) {
      old.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300 }).finished.then(() => old.remove());
    }
  };
  let step = 0;
  const next = () => {
    if (document.hidden || notes.matches(":hover")) return setTimeout(next, 1000);
    if (step < items.length) { push(html(items[step++])); setTimeout(next, 2600); }
    else push(codeCard);
  };
  notes.querySelector(".banner").dataset.depth = 0;
  if (!still) setTimeout(next, 4000);

  const stage = notes.closest(".stage");
  notes.addEventListener("click", (e) => {
    const btn = e.target.closest(".code");
    if (!btn || btn.disabled) return;
    btn.disabled = true;
    const label = btn.textContent;
    btn.textContent = tr ? "Kopyalandı" : "Copied";
    const box = stage.getBoundingClientRect();
    const at = (el) => { const r = el.getBoundingClientRect(); return { x: r.left - box.left, y: r.top - box.top, w: r.width, h: r.height }; };
    const phone = at(stage.querySelector(".phone"));
    const panel = at(stage.querySelector(".panel"));
    // The panel's clipboard row: 49% down the screenshot, 95% of its width, 12.5% of its width tall.
    const row = { x: panel.x + panel.w * 0.025, y: panel.y + panel.h * 0.492, w: panel.w * 0.95, h: panel.w * 0.125 };
    const chip = document.createElement("span");
    chip.className = "fly"; chip.setAttribute("aria-hidden", "true"); chip.textContent = "123456";
    const landed = document.createElement("span");
    landed.className = "landed"; landed.setAttribute("aria-hidden", "true");
    landed.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/></svg><span class="txt">123456</span><span class="ok">${tr ? "Kopyalandı" : "Copied"}</span>`;
    Object.assign(landed.style, { left: `${row.x}px`, top: `${row.y - row.h / 2}px`, width: `${row.w}px`, height: `${row.h}px`, fontSize: `${panel.w * 0.042}px` });
    const finish = () => {
      chip.remove(); stage.append(landed);
      setTimeout(() => {
        landed.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 300 }).finished.then(() => landed.remove());
        btn.textContent = label; btn.disabled = false;
      }, 2400);
    };
    if (still) return finish();
    stage.append(chip);
    const from = { x: phone.x + phone.w / 2, y: phone.y + phone.h * 0.14 };
    const to = { x: row.x + row.w * 0.3, y: row.y };
    const mid = { x: (from.x + to.x) / 2, y: Math.min(from.y, to.y) - 60 };
    chip.animate([
      { transform: `translate(${from.x}px, ${from.y}px) translate(-50%, -50%) scale(.6)`, opacity: 0 },
      { transform: `translate(${from.x}px, ${from.y}px) translate(-50%, -50%) scale(1)`, opacity: 1, offset: .15 },
      { transform: `translate(${mid.x}px, ${mid.y}px) translate(-50%, -50%) scale(1.05)`, offset: .55 },
      { transform: `translate(${to.x}px, ${to.y}px) translate(-50%, -50%) scale(.8)`, opacity: .9 },
    ], { duration: 1000, easing: "cubic-bezier(.45, 0, .2, 1)" }).finished.then(finish);
  });
}
