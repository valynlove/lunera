// Lunera Dedicated Changelog Controller (/changelog/)
// Supports instant search, era & category filters, milestone jumps,
// Deep Twilight Lavender dark theme, EN/ID bilingual UI,
// and offline file:// compatibility.

const CL_I18N = {
  en: {
    skipLink: "Skip to main content",
    navBackHome: "Home",
    navChangelog: "Changelog",
    navMilestones: "Milestones",
    navTimeline: "All releases",
    navMenuLabel: "Menu",
    downloadApkShort: "Download APK",
    backToLanding: "Back to landing page",
    heroKicker: "Complete release archive · v{first} to v{latest}",
    heroTitle: 'Every update,<br><span class="hero-title-accent">clearly documented</span>',
    heroLead: "Follow the evolution of Lunera from its first offline release to the Deep Twilight Lavender sanctuary era. Search any version, filter by era or category, or jump directly to major milestones.",
    statTotalLabel: "Total releases",
    statLatestLabel: "Latest build",
    statFirstLabel: "First release",
    statRangeLabel: "Timeline",
    milestonesEyebrow: "Jump to milestone",
    milestonesHint: "Select a major turning point to jump directly to its release notes",
    ms30: "Deep Twilight",
    ms23: "Cycle Insights",
    ms22: "Eternal Dusk",
    ms21: "Arcane Astral",
    ms110: "Body & Sizing",
    ms10: "Initial Launch",
    searchAria: "Search releases",
    searchPlaceholder: "Search version or feature (e.g. 3.0, biometric, widget, companion)...",
    highlightsOnly: "Major & Minor only",
    filterEraLabel: "Era",
    eraAll: "All eras",
    filterTypeLabel: "Type",
    typeAll: "All",
    typeAdded: "Added",
    typeChanged: "Changed",
    typeFixed: "Fixed",
    typeRemoved: "Removed",
    resetFilters: "Reset filters",
    emptyTitle: "No matching releases found",
    emptyDesc: "Try another keyword, clear a category filter, or switch back to all eras.",
    loadMore: "Show {n} more releases",
    loadAll: "Show all {n} matching releases",
    backToTop: "Top",
    showingOf: "Showing {shown} of {filtered} matching releases ({total} total)",
    showingSimple: "Showing {shown} of {total} releases (v{first} to v{latest})",
    badgeLatest: "Latest",
    badgeMajor: "Major",
    badgeMinor: "Minor",
    catAdded: "Added",
    catChanged: "Changed",
    catFixed: "Fixed",
    catRemoved: "Removed",
    githubTag: "GitHub tag",
    techDetailsLabel: "View detailed technical notes (EN)",
    archiveNote: "Early launch archive entry (English original)",
    eraDesc: {
      "v3.x": {
        title: "v3.x Era: Deep Twilight Lavender Sanctuary",
        sub: "Unified Deep Twilight Lavender smoked-glass identity, discreet personal sanctuary positioning, adaptive Companion chatroom & memory, minimalist DoseCard & More hub, and dark Android widgets"
      },
      "v2.x": {
        title: "v2.x Era: Eternal Dusk & Cycle Insights",
        sub: "Twilight visual system, pharmacokinetic insights, smart vial radar, companion tools, and Android home widgets"
      },
      "v1.x": {
        title: "v1.x Era: Offline-First Foundation",
        sub: "Biometric PIN lock, pharmacokinetic hormone curves, injection site rotation, body sizing, and encrypted backups"
      }
    },
    footerTagline: "A softer way to grow. A private, offline-first personal wellness and daily rhythm sanctuary in Deep Twilight Lavender, protected by biometric and decoy privacy.",
    footerNavTitle: "Navigation",
    footerCommunityTitle: "Open source & community",
    footerGithub: "GitHub repository",
    footerReleases: "GitHub Releases",
    footerRawMd: "Raw CHANGELOG.md",
    footerLicense: "License",
    footerDisclaimer: "Informational wellness tool, not medical advice."
  },
  id: {
    skipLink: "Lewati ke konten utama",
    navBackHome: "Beranda",
    navChangelog: "Changelog",
    navMilestones: "Milestone",
    navTimeline: "Semua rilis",
    navMenuLabel: "Menu",
    downloadApkShort: "Unduh APK",
    backToLanding: "Kembali ke halaman utama",
    heroKicker: "Arsip rilis lengkap · v{first} hingga v{latest}",
    heroTitle: 'Setiap pembaruan,<br><span class="hero-title-accent">terdokumentasi rapi</span>',
    heroLead: "Telusuri perjalanan Lunera sejak rilis offline pertama hingga era ruang tenang Deep Twilight Lavender. Cari versi apa pun, filter berdasarkan era atau kategori, atau lompat langsung ke milestone utama.",
    statTotalLabel: "Total rilis",
    statLatestLabel: "Versi terbaru",
    statFirstLabel: "Rilis perdana",
    statRangeLabel: "Rentang waktu",
    milestonesEyebrow: "Lompat ke milestone",
    milestonesHint: "Pilih tonggak versi besar untuk langsung menuju catatan rilisnya",
    ms30: "Deep Twilight",
    ms23: "Wawasan Siklus",
    ms22: "Eternal Dusk",
    ms21: "Arcane Astral",
    ms110: "Ukuran Tubuh",
    ms10: "Rilis Perdana",
    searchAria: "Cari rilis",
    searchPlaceholder: "Cari versi atau fitur (mis. 3.0, biometrik, widget, companion)...",
    highlightsOnly: "Hanya Major & Minor",
    filterEraLabel: "Era",
    eraAll: "Semua era",
    filterTypeLabel: "Tipe",
    typeAll: "Semua",
    typeAdded: "Baru",
    typeChanged: "Ubah",
    typeFixed: "Perbaikan",
    typeRemoved: "Hapus",
    resetFilters: "Reset filter",
    emptyTitle: "Tidak ada rilis yang cocok",
    emptyDesc: "Coba kata kunci lain, hapus filter kategori, atau kembali ke semua era.",
    loadMore: "Tampilkan {n} rilis lagi",
    loadAll: "Tampilkan semua {n} rilis",
    backToTop: "Atas",
    showingOf: "Menampilkan {shown} dari {filtered} rilis cocok (total {total})",
    showingSimple: "Menampilkan {shown} dari {total} rilis (v{first} hingga v{latest})",
    badgeLatest: "Terbaru",
    badgeMajor: "Major",
    badgeMinor: "Minor",
    catAdded: "Baru",
    catChanged: "Ubah",
    catFixed: "Perbaikan",
    catRemoved: "Hapus",
    githubTag: "Tag GitHub",
    techDetailsLabel: "Lihat detail teknis lengkap (EN)",
    archiveNote: "Arsip rilis awal (catatan asli Bahasa Inggris)",
    eraDesc: {
      "v3.x": {
        title: "Era v3.x: Ruang Tenang Deep Twilight Lavender",
        sub: "Identitas kaca gelap Deep Twilight Lavender, positioning ruang tenang privat yang tersamar, Ruang Obrolan Companion adaptif, DoseCard & hub More minimalis, serta widget Android gelap"
      },
      "v2.x": {
        title: "Era v2.x: Eternal Dusk & Wawasan Siklus",
        sub: "Sistem visual senja, analitik farmakokinetik, radar vial cerdas, fitur companion, dan widget layar beranda Android"
      },
      "v1.x": {
        title: "Era v1.x: Fondasi Offline-First",
        sub: "Kunci PIN biometrik, kurva hormon farmakokinetik, rotasi titik suntik, ukuran tubuh, dan cadangan terenkripsi"
      }
    },
    footerTagline: "Cara yang lebih lembut untuk bertumbuh. Ruang tenang kebugaran personal dan ritme harian offline-first bertema Deep Twilight Lavender dengan privasi biometrik dan kamuflase.",
    footerNavTitle: "Navigasi",
    footerCommunityTitle: "Open source & komunitas",
    footerGithub: "Repositori GitHub",
    footerReleases: "Rilis GitHub",
    footerRawMd: "CHANGELOG.md mentah",
    footerLicense: "Lisensi",
    footerDisclaimer: "Alat informasi kesehatan mandiri, bukan nasihat medis."
  }
};

const DATA = window.LUNERA_CHANGELOG || {
  latestVersion: "3.0.14",
  firstVersion: "1.0.0",
  totalReleases: 0,
  eraCounts: {},
  releases: []
};

const state = {
  lang: "en",
  era: "all",
  type: "all",
  highlightsOnly: false,
  query: "",
  visibleLimit: 15,
  highlightedVersion: null
};

const INITIAL_PAGE_SIZE = 15;
const LOAD_STEP = 25;

function t(key, vars) {
  const dict = CL_I18N[state.lang] || CL_I18N.en;
  let val = dict[key] !== undefined ? dict[key] : (CL_I18N.en[key] || key);
  if (vars && typeof val === "string") {
    Object.keys(vars).forEach((k) => {
      val = val.replace(new RegExp("\\{" + k + "\\}", "g"), String(vars[k]));
    });
  }
  return val;
}

function formatIsoDate(iso, lang) {
  if (!iso) return "";
  const parts = iso.split("-").map(Number);
  if (parts.length !== 3) return iso;
  const d = new Date(Date.UTC(parts[0], parts[1] - 1, parts[2]));
  try {
    return new Intl.DateTimeFormat(lang === "id" ? "id-ID" : "en-US", {
      year: "numeric",
      month: "short",
      day: "numeric",
      timeZone: "UTC"
    }).format(d);
  } catch (_) {
    return iso;
  }
}

function formatMonthYear(iso, lang) {
  if (!iso) return "";
  const parts = iso.split("-").map(Number);
  if (parts.length !== 3) return iso;
  const d = new Date(Date.UTC(parts[0], parts[1] - 1, parts[2]));
  try {
    return new Intl.DateTimeFormat(lang === "id" ? "id-ID" : "en-US", {
      year: "numeric",
      month: "short",
      timeZone: "UTC"
    }).format(d);
  } catch (_) {
    return iso;
  }
}

/** Safely render inline `code` and **bold** spans without raw innerHTML injection. */
function appendFormattedText(parent, text) {
  const tokenRe = /(`[^`]+`|\*\*[^*]+\*\*)/g;
  let lastIndex = 0;
  let match;
  while ((match = tokenRe.exec(text)) !== null) {
    if (match.index > lastIndex) {
      parent.appendChild(document.createTextNode(text.slice(lastIndex, match.index)));
    }
    const token = match[0];
    if (token.startsWith("`") && token.endsWith("`")) {
      const code = document.createElement("code");
      code.textContent = token.slice(1, -1);
      parent.appendChild(code);
    } else if (token.startsWith("**") && token.endsWith("**")) {
      const strong = document.createElement("strong");
      strong.textContent = token.slice(2, -2);
      parent.appendChild(strong);
    }
    lastIndex = tokenRe.lastIndex;
  }
  if (lastIndex < text.length) {
    parent.appendChild(document.createTextNode(text.slice(lastIndex)));
  }
}

function getFilteredReleases() {
  const q = state.query.trim().toLowerCase();
  return DATA.releases.filter((rel) => {
    if (state.era !== "all" && rel.era !== state.era) return false;
    if (state.highlightsOnly && rel.tier === "patch" && rel.version !== DATA.latestVersion) {
      return false;
    }
    if (state.type !== "all") {
      const hasEnType = rel.en.some((g) => g.type === state.type);
      const hasIdType = rel.id.some((g) => g.type === state.type);
      if (!hasEnType && !hasIdType) return false;
    }
    if (q) {
      if (rel.version.toLowerCase().includes(q) || ("v" + rel.version).toLowerCase().includes(q)) {
        return true;
      }
      if (rel.date.toLowerCase().includes(q)) return true;
      const enHit = rel.en.some(
        (g) =>
          (g.title && g.title.toLowerCase().includes(q)) ||
          (g.summary && g.summary.toLowerCase().includes(q)) ||
          (g.details && g.details.some((d) => d.toLowerCase().includes(q)))
      );
      if (enHit) return true;
      const idHit = rel.id.some((g) => g.text && g.text.toLowerCase().includes(q));
      if (idHit) return true;
      return false;
    }
    return true;
  });
}

function buildCategoryBadge(type) {
  const span = document.createElement("span");
  const norm = ["added", "changed", "fixed", "removed"].includes(type) ? type : "changed";
  span.className = "cl-badge cl-badge-" + norm;
  const labelKey = "cat" + norm.charAt(0).toUpperCase() + norm.slice(1);
  span.textContent = t(labelKey);
  return span;
}

function buildEnItemsList(items, typeFilter) {
  const wrap = document.createElement("div");
  wrap.className = "cl-items";
  const filtered = typeFilter === "all" ? items : items.filter((g) => g.type === typeFilter);
  filtered.forEach((group) => {
    const row = document.createElement("div");
    row.className = "cl-item";
    row.appendChild(buildCategoryBadge(group.type));

    const content = document.createElement("div");
    content.className = "cl-item-content";

    if (group.title) {
      const titleEl = document.createElement("span");
      titleEl.className = "cl-item-title";
      appendFormattedText(titleEl, group.title);
      content.appendChild(titleEl);
    }
    if (group.summary) {
      const p = document.createElement("p");
      p.className = "cl-item-summary";
      appendFormattedText(p, group.summary);
      content.appendChild(p);
    }
    if (group.details && group.details.length > 0) {
      const ul = document.createElement("ul");
      ul.className = "cl-sublist";
      group.details.forEach((detail) => {
        const li = document.createElement("li");
        appendFormattedText(li, detail);
        ul.appendChild(li);
      });
      content.appendChild(ul);
    }

    row.appendChild(content);
    wrap.appendChild(row);
  });
  return wrap;
}

function buildIdItemsList(items, typeFilter) {
  const wrap = document.createElement("div");
  wrap.className = "cl-items";
  const filtered = typeFilter === "all" ? items : items.filter((g) => g.type === typeFilter);
  filtered.forEach((item) => {
    const row = document.createElement("div");
    row.className = "cl-item";
    row.appendChild(buildCategoryBadge(item.type));

    const content = document.createElement("div");
    content.className = "cl-item-content";
    const p = document.createElement("p");
    p.className = "cl-item-summary";
    appendFormattedText(p, item.text);
    content.appendChild(p);
    row.appendChild(content);
    wrap.appendChild(row);
  });
  return wrap;
}

function buildReleaseCard(rel) {
  const isLatest = rel.version === DATA.latestVersion;
  const article = document.createElement("article");
  article.className = "cl-card";
  article.id = "v-" + rel.version.replace(/\./g, "-");
  if (isLatest) article.classList.add("is-latest");
  else if (rel.tier === "major") article.classList.add("is-major");
  else if (rel.tier === "minor") article.classList.add("is-minor");
  if (state.highlightedVersion === rel.version) article.classList.add("is-highlighted");

  const head = document.createElement("div");
  head.className = "cl-card-head";

  const titleRow = document.createElement("div");
  titleRow.className = "cl-card-title-row";

  const h3 = document.createElement("h3");
  h3.className = "cl-version-heading";
  h3.textContent = "v" + rel.version;
  titleRow.appendChild(h3);

  if (isLatest) {
    const b = document.createElement("span");
    b.className = "cl-tier-badge cl-tier-latest";
    b.textContent = t("badgeLatest");
    titleRow.appendChild(b);
  } else if (rel.tier === "major") {
    const b = document.createElement("span");
    b.className = "cl-tier-badge cl-tier-major";
    b.textContent = t("badgeMajor");
    titleRow.appendChild(b);
  } else if (rel.tier === "minor") {
    const b = document.createElement("span");
    b.className = "cl-tier-badge cl-tier-minor";
    b.textContent = t("badgeMinor");
    titleRow.appendChild(b);
  }

  const meta = document.createElement("div");
  meta.className = "cl-card-meta";

  const timeEl = document.createElement("time");
  timeEl.dateTime = rel.date;
  timeEl.textContent = formatIsoDate(rel.date, state.lang);
  meta.appendChild(timeEl);

  const ghLink = document.createElement("a");
  ghLink.className = "cl-tag-link";
  ghLink.href = "https://github.com/valynlove/lunera/releases/tag/v" + rel.version;
  ghLink.target = "_blank";
  ghLink.rel = "noopener";
  ghLink.appendChild(document.createTextNode(t("githubTag")));
  const srVer = document.createElement("span");
  srVer.className = "sr-only";
  srVer.textContent = " v" + rel.version;
  ghLink.appendChild(srVer);
  const ico = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  ico.setAttribute("viewBox", "0 0 24 24");
  ico.setAttribute("fill", "none");
  ico.setAttribute("stroke", "currentColor");
  ico.setAttribute("stroke-width", "1.75");
  ico.setAttribute("aria-hidden", "true");
  const l1 = document.createElementNS("http://www.w3.org/2000/svg", "line");
  l1.setAttribute("x1", "7"); l1.setAttribute("y1", "17"); l1.setAttribute("x2", "17"); l1.setAttribute("y2", "7");
  const p1 = document.createElementNS("http://www.w3.org/2000/svg", "polyline");
  p1.setAttribute("points", "7 7 17 7 17 17");
  ico.appendChild(l1);
  ico.appendChild(p1);
  ghLink.appendChild(ico);
  meta.appendChild(ghLink);

  head.appendChild(titleRow);
  head.appendChild(meta);
  article.appendChild(head);

  const useId = state.lang === "id" && rel.id && rel.id.length > 0;
  if (useId) {
    const idMatching = state.type === "all"
      ? rel.id
      : rel.id.filter((g) => g.type === state.type);
    if (idMatching.length > 0) {
      article.appendChild(buildIdItemsList(rel.id, state.type));
      if (rel.en && rel.en.length > 0) {
        const details = document.createElement("details");
        details.className = "cl-tech-details";
        details.lang = "en";
        const sum = document.createElement("summary");
        sum.textContent = t("techDetailsLabel");
        details.appendChild(sum);
        details.appendChild(buildEnItemsList(rel.en, state.type));
        article.appendChild(details);
      }
    } else {
      article.appendChild(buildEnItemsList(rel.en, state.type));
    }
  } else {
    if (state.lang === "id") {
      const note = document.createElement("p");
      note.className = "cl-archive-note";
      note.textContent = t("archiveNote");
      article.appendChild(note);
    }
    article.appendChild(buildEnItemsList(rel.en, state.type));
  }

  return article;
}

function buildEraDivider(era) {
  const div = document.createElement("div");
  div.className = "cl-era-divider";
  const dict = (CL_I18N[state.lang] || CL_I18N.en).eraDesc[era] || { title: era, sub: "" };
  const h = document.createElement("h2");
  h.className = "cl-era-title";
  h.textContent = dict.title;
  const sub = document.createElement("span");
  sub.className = "cl-era-sub";
  sub.textContent = dict.sub;
  div.appendChild(h);
  div.appendChild(sub);
  return div;
}

function renderTimeline() {
  const container = document.getElementById("cl-timeline");
  const emptyEl = document.getElementById("cl-empty-state");
  const pagEl = document.getElementById("cl-pagination");
  const loadMoreBtn = document.getElementById("cl-load-more");
  const loadAllBtn = document.getElementById("cl-load-all");
  const statusEl = document.getElementById("cl-result-status");
  const resetBtn = document.getElementById("cl-reset-btn");
  if (!container) return;

  const filtered = getFilteredReleases();
  const isFiltered =
    state.era !== "all" ||
    state.type !== "all" ||
    state.highlightsOnly ||
    state.query.trim().length > 0;

  if (resetBtn) resetBtn.hidden = !isFiltered;

  container.textContent = "";

  if (filtered.length === 0) {
    if (emptyEl) emptyEl.hidden = false;
    if (pagEl) pagEl.hidden = true;
    if (statusEl) {
      statusEl.textContent = t("showingOf", {
        shown: 0,
        filtered: 0,
        total: DATA.totalReleases
      });
    }
    return;
  }

  if (emptyEl) emptyEl.hidden = true;

  const shownList = filtered.slice(0, state.visibleLimit);
  const frag = document.createDocumentFragment();
  let lastEra = null;

  shownList.forEach((rel) => {
    if (rel.era !== lastEra) {
      frag.appendChild(buildEraDivider(rel.era));
      lastEra = rel.era;
    }
    frag.appendChild(buildReleaseCard(rel));
  });

  container.appendChild(frag);
  applyTimelineMotion(container);
  bindGlassSheen(container);

  const remaining = filtered.length - shownList.length;
  if (pagEl) pagEl.hidden = remaining <= 0;
  if (loadMoreBtn && remaining > 0) {
    loadMoreBtn.textContent = t("loadMore", { n: Math.min(LOAD_STEP, remaining) });
  }
  if (loadAllBtn && remaining > 0) {
    loadAllBtn.textContent = t("loadAll", { n: filtered.length });
  }

  if (statusEl) {
    statusEl.textContent = isFiltered
      ? t("showingOf", {
          shown: shownList.length,
          filtered: filtered.length,
          total: DATA.totalReleases
        })
      : t("showingSimple", {
          shown: shownList.length,
          total: DATA.totalReleases,
          first: DATA.firstVersion,
          latest: DATA.latestVersion
        });
  }
}

function applyI18n() {
  document.documentElement.lang = state.lang;
  const vars = {
    first: DATA.firstVersion,
    latest: DATA.latestVersion
  };

  document.querySelectorAll("[data-i18n]").forEach((el) => {
    const key = el.getAttribute("data-i18n");
    if (key) el.textContent = t(key, vars);
  });

  document.querySelectorAll("[data-i18n-html]").forEach((el) => {
    const key = el.getAttribute("data-i18n-html");
    const dict = CL_I18N[state.lang] || CL_I18N.en;
    if (key && dict[key]) el.innerHTML = dict[key];
  });

  const searchInput = document.getElementById("cl-search");
  if (searchInput) searchInput.placeholder = t("searchPlaceholder");

  const rangeEl = document.getElementById("stat-range");
  if (rangeEl && DATA.firstDate && DATA.latestDate) {
    rangeEl.textContent =
      formatMonthYear(DATA.firstDate, state.lang) +
      " - " +
      formatMonthYear(DATA.latestDate, state.lang);
  }

  document.querySelectorAll(".lang-btn").forEach((btn) => {
    const active = btn.getAttribute("data-lang") === state.lang;
    btn.classList.toggle("active", active);
    btn.setAttribute("aria-pressed", String(active));
  });
}

function resetFilters() {
  state.era = "all";
  state.type = "all";
  state.highlightsOnly = false;
  state.query = "";
  state.visibleLimit = INITIAL_PAGE_SIZE;
  state.highlightedVersion = null;

  const searchInput = document.getElementById("cl-search");
  const clearBtn = document.getElementById("cl-search-clear");
  if (searchInput) searchInput.value = "";
  if (clearBtn) clearBtn.hidden = true;

  const hlBtn = document.getElementById("cl-highlights-btn");
  if (hlBtn) hlBtn.setAttribute("aria-pressed", "false");

  document.querySelectorAll("[data-era]").forEach((b) => {
    const on = b.getAttribute("data-era") === "all";
    b.classList.toggle("active", on);
    b.setAttribute("aria-pressed", String(on));
  });
  document.querySelectorAll("[data-type]").forEach((b) => {
    const on = b.getAttribute("data-type") === "all";
    b.classList.toggle("active", on);
    b.setAttribute("aria-pressed", String(on));
  });

  renderTimeline();
  requestAnimationFrame(syncFilterLenses);
}

function jumpToVersion(targetVer) {
  state.era = "all";
  state.type = "all";
  state.highlightsOnly = false;
  state.query = "";
  const searchInput = document.getElementById("cl-search");
  const clearBtn = document.getElementById("cl-search-clear");
  if (searchInput) searchInput.value = "";
  if (clearBtn) clearBtn.hidden = true;
  const hlBtn = document.getElementById("cl-highlights-btn");
  if (hlBtn) hlBtn.setAttribute("aria-pressed", "false");
  document.querySelectorAll("[data-era]").forEach((b) => {
    const on = b.getAttribute("data-era") === "all";
    b.classList.toggle("active", on);
    b.setAttribute("aria-pressed", String(on));
  });
  document.querySelectorAll("[data-type]").forEach((b) => {
    const on = b.getAttribute("data-type") === "all";
    b.classList.toggle("active", on);
    b.setAttribute("aria-pressed", String(on));
  });
  requestAnimationFrame(syncFilterLenses);

  const idx = DATA.releases.findIndex((r) => r.version === targetVer);
  if (idx === -1) return;

  if (idx >= state.visibleLimit) {
    state.visibleLimit = idx + 8;
  }
  state.highlightedVersion = targetVer;
  renderTimeline();

  const card = document.getElementById("v-" + targetVer.replace(/\./g, "-"));
  if (card) {
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    card.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "start" });
    if (!reduce) {
      card.classList.remove("cl-reveal-wait", "cl-focal-pulse");
      void card.offsetWidth;
      card.classList.add("cl-focal-pulse");
    }
  }
}

function initOfflineLinks() {
  if (window.location.protocol !== "file:") return;
  document.querySelectorAll("[data-home-link]").forEach((a) => {
    a.setAttribute("href", "../index.html");
  });
}

let syncClNavPill = () => {};
let syncFilterLenses = () => {};
let timelineRevealObserver = null;

function initFilterGlassLenses() {
  const tracks = Array.from(document.querySelectorAll(".cl-lens-track"));
  if (!tracks.length) return;

  const moveTrackLens = (track) => {
    const lens = track.querySelector(".cl-v5-lens");
    const active = track.querySelector(".cl-chip.active");
    if (!lens || !active) return;
    const width = active.offsetWidth;
    if (width <= 0) return;
    track.classList.add("has-lens");
    lens.style.width = `${width}px`;
    lens.style.transform = `translate3d(${active.offsetLeft}px, 0, 0)`;
    lens.classList.add("is-ready");
  };

  syncFilterLenses = () => {
    tracks.forEach(moveTrackLens);
  };

  if ("ResizeObserver" in window) {
    const ro = new ResizeObserver(() => requestAnimationFrame(syncFilterLenses));
    tracks.forEach((t) => ro.observe(t));
  }
  window.addEventListener("resize", () => requestAnimationFrame(syncFilterLenses), { passive: true });
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => requestAnimationFrame(syncFilterLenses));
  }
  requestAnimationFrame(syncFilterLenses);
}

let sheenDelegated = false;

function bindGlassSheen() {
  if (sheenDelegated) return;
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  if (!window.matchMedia("(hover: hover) and (pointer: fine)").matches) return;
  sheenDelegated = true;

  const SHEEN_SELECTOR = ".cl-stat-card, .cl-milestone-pill, .cl-card";
  let activeEl = null;
  let activeRect = null;
  let rafId = 0;
  let lastClientX = 0;
  let lastClientY = 0;

  const invalidateRect = () => {
    activeRect = null;
  };
  window.addEventListener("scroll", invalidateRect, { passive: true });
  window.addEventListener("resize", invalidateRect, { passive: true });

  document.addEventListener(
    "pointermove",
    (e) => {
      const target = e.target && e.target.closest ? e.target.closest(SHEEN_SELECTOR) : null;
      if (target !== activeEl) {
        if (activeEl) activeEl.style.setProperty("--sheen-o", "0");
        activeEl = target;
        activeRect = null;
      }
      if (!activeEl) return;
      lastClientX = e.clientX;
      lastClientY = e.clientY;
      if (rafId) return;
      rafId = requestAnimationFrame(() => {
        rafId = 0;
        if (!activeEl) return;
        if (!activeRect) activeRect = activeEl.getBoundingClientRect();
        activeEl.style.setProperty("--mx", `${Math.round(lastClientX - activeRect.left)}px`);
        activeEl.style.setProperty("--my", `${Math.round(lastClientY - activeRect.top)}px`);
        activeEl.style.setProperty("--sheen-o", "0.14");
      });
    },
    { passive: true }
  );

  document.addEventListener(
    "pointerout",
    (e) => {
      if (!activeEl) return;
      const related = e.relatedTarget;
      if (!related || !activeEl.contains(related)) {
        activeEl.style.setProperty("--sheen-o", "0");
        activeEl = null;
        activeRect = null;
      }
    },
    { passive: true }
  );
}

function applyTimelineMotion(container) {
  if (timelineRevealObserver) {
    timelineRevealObserver.disconnect();
    timelineRevealObserver = null;
  }
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

  const items = Array.from(container.querySelectorAll(".cl-era-divider, .cl-card"));
  if (!items.length) return;

  const viewportH = window.innerHeight || 900;
  let immediateIdx = 0;
  const deferred = [];

  items.forEach((el) => {
    const rect = el.getBoundingClientRect();
    if (rect.top < viewportH * 1.05 && immediateIdx < 6) {
      el.style.setProperty("--cl-delay", `${immediateIdx * 42}ms`);
      el.classList.add("cl-reveal-in");
      immediateIdx += 1;
    } else {
      el.classList.add("cl-reveal-wait");
      deferred.push(el);
    }
  });

  if (!deferred.length || !("IntersectionObserver" in window)) {
    deferred.forEach((el) => el.classList.remove("cl-reveal-wait"));
    return;
  }

  timelineRevealObserver = new IntersectionObserver(
    (entries, obs) => {
      let batch = 0;
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        const target = entry.target;
        target.classList.remove("cl-reveal-wait");
        target.style.setProperty("--cl-delay", `${Math.min(batch, 3) * 40}ms`);
        target.classList.add("cl-reveal-in");
        obs.unobserve(target);
        batch += 1;
      });
    },
    { rootMargin: "0px 0px -6% 0px", threshold: 0.04 }
  );

  deferred.forEach((el) => timelineRevealObserver.observe(el));
}

function initNavGlassPill() {
  const navList = document.querySelector(".site-header .nav-list");
  if (!navList) return;

  let pill = navList.querySelector(".nav-glass-pill");
  if (!pill) {
    pill = document.createElement("span");
    pill.className = "nav-glass-pill";
    pill.setAttribute("aria-hidden", "true");
    navList.prepend(pill);
  }
  navList.classList.add("has-glass-pill");

  const moveToLink = (targetLink) => {
    if (!targetLink || window.innerWidth <= 1024) {
      pill.classList.remove("is-ready");
      return;
    }
    const listRect = navList.getBoundingClientRect();
    const linkRect = targetLink.getBoundingClientRect();
    if (linkRect.width <= 0) return;
    pill.style.width = `${Math.round(linkRect.width)}px`;
    pill.style.transform = `translate3d(${Math.round(linkRect.left - listRect.left)}px, 0, 0)`;
    pill.classList.add("is-ready");
  };

  syncClNavPill = () => {
    const active = navList.querySelector(".nav-link.on") || navList.querySelector(".nav-link");
    moveToLink(active);
  };

  navList.querySelectorAll(".nav-link").forEach((link) => {
    link.addEventListener("mouseenter", () => moveToLink(link));
    link.addEventListener("focus", () => moveToLink(link));
  });
  navList.addEventListener("mouseleave", () => syncClNavPill());
  navList.addEventListener("focusout", (e) => {
    if (!navList.contains(e.relatedTarget)) syncClNavPill();
  });
  window.addEventListener("resize", () => requestAnimationFrame(syncClNavPill), { passive: true });
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => requestAnimationFrame(syncClNavPill));
  }
  requestAnimationFrame(syncClNavPill);
}

function initHeaderAndScroll() {
  const header = document.getElementById("site-header");
  const backTop = document.getElementById("cl-back-top");
  const progressBar = document.getElementById("cl-scroll-progress");
  let scrollRaf = 0;
  const updateScroll = () => {
    scrollRaf = 0;
    const y = window.scrollY || 0;
    if (header) header.classList.toggle("scrolled", y > 24);
    if (backTop) backTop.hidden = y < 480;
    if (progressBar) {
      const maxScroll = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
      const ratio = Math.min(1, Math.max(0, y / maxScroll));
      progressBar.style.setProperty("--cl-scroll-p", ratio.toFixed(4));
    }
  };
  const onScroll = () => {
    if (!scrollRaf) scrollRaf = requestAnimationFrame(updateScroll);
  };
  window.addEventListener("scroll", onScroll, { passive: true });
  updateScroll();

  if (backTop) {
    backTop.addEventListener("click", () => {
      const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      window.scrollTo({ top: 0, behavior: reduce ? "auto" : "smooth" });
    });
  }

  const mobileToggle = document.getElementById("mobile-toggle");
  const navList = document.querySelector(".site-header .nav-list");
  if (mobileToggle && navList) {
    const closeNav = () => {
      navList.classList.remove("active");
      mobileToggle.setAttribute("aria-expanded", "false");
    };
    mobileToggle.addEventListener("click", () => {
      const open = navList.classList.toggle("active");
      mobileToggle.setAttribute("aria-expanded", String(open));
    });
    navList.querySelectorAll("a").forEach((link) => {
      link.addEventListener("click", closeNav);
    });
    document.addEventListener("click", (e) => {
      if (navList.classList.contains("active") && header && !header.contains(e.target)) {
        closeNav();
      }
    });
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && navList.classList.contains("active")) {
        closeNav();
        mobileToggle.focus();
      }
    });
  }
}

function init() {
  initOfflineLinks();

  try {
    const savedLang = localStorage.getItem("lunera_lang");
    if (savedLang === "id" || savedLang === "en") state.lang = savedLang;
  } catch (_) {}

  const headerVer = document.getElementById("cl-header-ver");
  if (headerVer) headerVer.textContent = "v" + DATA.latestVersion;
  const mobileVer = document.getElementById("cl-mobile-ver");
  if (mobileVer) mobileVer.textContent = "v" + DATA.latestVersion;
  const statTotal = document.getElementById("stat-total");
  if (statTotal) statTotal.textContent = String(DATA.totalReleases);
  const statLatest = document.getElementById("stat-latest");
  if (statLatest) statLatest.textContent = "v" + DATA.latestVersion;
  const statFirst = document.getElementById("stat-first");
  if (statFirst) statFirst.textContent = "v" + DATA.firstVersion;

  ["v3", "v2", "v1"].forEach((key) => {
    const el = document.getElementById("count-" + key);
    if (el) el.textContent = "(" + (DATA.eraCounts[key + ".x"] || 0) + ")";
  });

  document.querySelectorAll(".lang-btn").forEach((btn) => {
    btn.addEventListener("click", () => {
      const next = btn.getAttribute("data-lang");
      if (next !== "en" && next !== "id") return;
      state.lang = next;
      try {
        localStorage.setItem("lunera_lang", next);
      } catch (_) {}
      applyI18n();
      requestAnimationFrame(() => {
        syncClNavPill();
        syncFilterLenses();
      });
      renderTimeline();
    });
  });

  const searchInput = document.getElementById("cl-search");
  const clearBtn = document.getElementById("cl-search-clear");
  let searchTimer = 0;
  if (searchInput) {
    searchInput.addEventListener("input", () => {
      state.query = searchInput.value;
      state.visibleLimit = INITIAL_PAGE_SIZE;
      state.highlightedVersion = null;
      if (clearBtn) clearBtn.hidden = state.query.length === 0;
      clearTimeout(searchTimer);
      searchTimer = window.setTimeout(renderTimeline, 120);
    });
  }
  if (clearBtn && searchInput) {
    clearBtn.addEventListener("click", () => {
      clearTimeout(searchTimer);
      searchInput.value = "";
      state.query = "";
      clearBtn.hidden = true;
      state.visibleLimit = INITIAL_PAGE_SIZE;
      renderTimeline();
      searchInput.focus();
    });
  }

  const hlBtn = document.getElementById("cl-highlights-btn");
  if (hlBtn) {
    hlBtn.addEventListener("click", () => {
      state.highlightsOnly = !state.highlightsOnly;
      state.visibleLimit = INITIAL_PAGE_SIZE;
      hlBtn.setAttribute("aria-pressed", String(state.highlightsOnly));
      renderTimeline();
    });
  }

  document.querySelectorAll("[data-era]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.era = btn.getAttribute("data-era") || "all";
      state.visibleLimit = INITIAL_PAGE_SIZE;
      state.highlightedVersion = null;
      document.querySelectorAll("[data-era]").forEach((b) => {
        const on = b === btn;
        b.classList.toggle("active", on);
        b.setAttribute("aria-pressed", String(on));
      });
      requestAnimationFrame(syncFilterLenses);
      renderTimeline();
    });
  });

  document.querySelectorAll("[data-type]").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.type = btn.getAttribute("data-type") || "all";
      state.visibleLimit = INITIAL_PAGE_SIZE;
      state.highlightedVersion = null;
      document.querySelectorAll("[data-type]").forEach((b) => {
        const on = b === btn;
        b.classList.toggle("active", on);
        b.setAttribute("aria-pressed", String(on));
      });
      requestAnimationFrame(syncFilterLenses);
      renderTimeline();
    });
  });

  document.querySelectorAll("[data-jump]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = btn.getAttribute("data-jump");
      if (target) jumpToVersion(target);
    });
  });

  const resetBtn = document.getElementById("cl-reset-btn");
  const emptyReset = document.getElementById("cl-empty-reset");
  if (resetBtn) resetBtn.addEventListener("click", resetFilters);
  if (emptyReset) emptyReset.addEventListener("click", resetFilters);

  const loadMoreBtn = document.getElementById("cl-load-more");
  const loadAllBtn = document.getElementById("cl-load-all");
  if (loadMoreBtn) {
    loadMoreBtn.addEventListener("click", () => {
      state.visibleLimit += LOAD_STEP;
      renderTimeline();
    });
  }
  if (loadAllBtn) {
    loadAllBtn.addEventListener("click", () => {
      state.visibleLimit = DATA.totalReleases;
      renderTimeline();
    });
  }

  initHeaderAndScroll();
  initNavGlassPill();
  initFilterGlassLenses();
  bindGlassSheen(document);
  applyI18n();
  requestAnimationFrame(() => {
    syncClNavPill();
    syncFilterLenses();
  });
  renderTimeline();

  if (window.location.hash && window.location.hash.startsWith("#v-")) {
    const ver = window.location.hash.slice(3).replace(/-/g, ".");
    jumpToVersion(ver);
  }
}

document.addEventListener("DOMContentLoaded", init);
