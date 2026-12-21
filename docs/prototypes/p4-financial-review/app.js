/*
 * Personal Ledger P4.0.1 — single recommended prototype.
 *
 * Recommended design: the clear ledger structure of P4.0's direction A with
 * the reading rhythm of direction B. No design-direction chooser; no themes.
 * All money goes through one privacy policy. All report values and bill rows
 * come from the same deterministic transaction list.
 */
(function () {
  "use strict";

  const M = window.P4Model;
  const I = window.P4I18n;

  const VALID_SCREENS = ["entry-stats", "entry-me", "home", "bills", "share"];
  const VALID_LANGS = ["zh-Hans", "zh-Hant", "en"];
  const VALID_THEMES = ["light", "dark"];
  const VALID_TEXT = ["normal", "large"];
  const VALID_KINDS = ["month", "year"];
  const MASK = "••••";

  const state = {
    scenario: "complete",
    lang: "zh-Hans",
    theme: "light",
    textSize: "normal",
    screen: "home",
    entryOrigin: "entry-stats",
    kind: "month",
    monthKey: "2026-11",
    year: 2025,
    hideAmounts: false,
    evidenceOpen: { main: false, streak: false },
    billContext: null,
    billSelectedKey: null,
    billReturnScreen: "home",
    returnScroll: 0,
    returnFocusKey: null,
    shareReturn: "home",
    share: { includeAmounts: false, includeCategories: false, includeBrand: false }
  };

  const els = {};
  let toastTimer = 0;

  const ICON_BODIES = {
    chevronLeft: '<path d="M14.5 5.5 8 12l6.5 6.5"/>',
    chevronRight: '<path d="m9.5 5.5 6.5 6.5-6.5 6.5"/>',
    eye: '<path d="M2.5 12s3.5-6.2 9.5-6.2 9.5 6.2 9.5 6.2-3.5 6.2-9.5 6.2S2.5 12 2.5 12Z"/><circle cx="12" cy="12" r="2.6"/>',
    eyeOff: '<path d="M3 3l18 18M10.6 5.9A10 10 0 0 1 12 5.8c6 0 9.5 6.2 9.5 6.2a17 17 0 0 1-3.1 3.8M6.4 7.6A17 17 0 0 0 2.5 12s3.5 6.2 9.5 6.2c1.3 0 2.5-.3 3.6-.8"/><path d="M9.9 9.9a3 3 0 0 0 4.2 4.2"/>',
    share: '<path d="M12 15V3m0 0L8 7m4-4 4 4"/><path d="M5 12.5V19a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-6.5"/>',
    info: '<circle cx="12" cy="12" r="9"/><path d="M12 10.5v6M12 7.2v.2"/>',
    home: '<path d="M3.5 11.5 12 4l8.5 7.5"/><path d="M5.5 10.2v9h4.8v-5h3.4v5h4.8v-9"/>',
    dining: '<path d="M7 3v8M4.5 3v4.5a2.5 2.5 0 0 0 5 0V3M7 11v10M17 3v18M17 3c2.6 1.6 2.7 5.3 0 7"/>',
    transit: '<rect x="5" y="3.5" width="14" height="15" rx="3"/><path d="M5 11h14M8 18.5l-1.5 2M16 18.5l1.5 2M8 14.3h.01M16 14.3h.01"/>',
    bag: '<path d="M5 8.5h14l1 11.5H4L5 8.5Z"/><path d="M8.5 9V7a3.5 3.5 0 0 1 7 0v2"/>',
    book: '<path d="M12 6.5C9.8 5 6.8 4.8 4.5 5.4v13c2.3-.6 5.3-.4 7.5 1.1 2.2-1.5 5.2-1.7 7.5-1.1v-13c-2.3-.6-5.3-.4-7.5 1.1Z"/><path d="M12 6.5v13"/>',
    health: '<path d="M20.5 8.5c0 4.7-8.5 10-8.5 10s-8.5-5.3-8.5-10A4.5 4.5 0 0 1 12 6a4.5 4.5 0 0 1 8.5 2.5Z"/><path d="M12 9v4M10 11h4"/>',
    receipt: '<path d="M6.5 3.5h11v17l-2.2-1.6-2.2 1.6-2.2-1.6-2.2 1.6-2.2-1.6V3.5Z"/><path d="M9 8h6M9 12h6M9 16h3.5"/>',
    arrowRight: '<path d="M4 12h15M13 6l6 6-6 6"/>',
    list: '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M8 9h8M8 12.5h8M8 16h5"/>',
    bars: '<path d="M5 19v-8M10 19V5M15 19v-6M20 19V9"/>',
    plus: '<circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/>',
    me: '<path d="M4 7h8M16 7h4M4 17h4M12 17h8"/><circle cx="14" cy="7" r="2"/><circle cx="10" cy="17" r="2"/>',
    download: '<path d="M12 3v12m0 0-4.5-4.5M12 15l4.5-4.5M4.5 20h15"/>',
    tag: '<path d="M3.5 12.2V4.5a1 1 0 0 1 1-1h7.7l8.3 8.3-8.7 8.7-8.3-8.3Z"/><circle cx="8.2" cy="8.2" r="1.2" fill="currentColor" stroke="none"/>',
    grid: '<rect x="4" y="4" width="6" height="6" rx="1.5"/><rect x="14" y="4" width="6" height="6" rx="1.5"/><rect x="4" y="14" width="6" height="6" rx="1.5"/><rect x="14" y="14" width="6" height="6" rx="1.5"/>',
    store: '<path d="M4 10h16l-1.5-5h-13L4 10Z"/><path d="M5 10v10h14V10M9 20v-5h6v5"/>',
    archive: '<rect x="3.5" y="5" width="17" height="4.5" rx="1.5"/><path d="M5.5 9.5V20h13V9.5M9.5 13.5h5"/>',
    globe: '<circle cx="12" cy="12" r="9"/><path d="M3.5 12h17M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M18.7 5.3l-1.4 1.4M6.7 17.3l-1.4 1.4"/>',
    close: '<path d="M6 6l12 12M18 6 6 18"/>',
    check: '<path d="m5 12.5 4.5 4.5L19 7"/>',
    globe2: '<circle cx="12" cy="12" r="9"/><path d="M3.5 12h17M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>'
  };

  function qs(selector, root) { return (root || document).querySelector(selector); }
  function qsa(selector, root) { return Array.from((root || document).querySelectorAll(selector)); }
  function icon(name, size) {
    const body = ICON_BODIES[name] || ICON_BODIES.info;
    const dim = size || 20;
    return '<svg class="icon" width="' + dim + '" height="' + dim + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">' + body + "</svg>";
  }
  function brandMark(size) {
    const dim = size || 22;
    return '<svg class="small-mark" width="' + dim + '" height="' + dim + '" viewBox="0 0 36 36" aria-hidden="true" focusable="false"><rect x="2" y="2" width="32" height="32" rx="10" fill="currentColor"></rect><path d="M11 11.5h14M11 18h14M11 24.5h8" fill="none" stroke="var(--brand-ink, #fff)" stroke-width="2.2" stroke-linecap="round"></path><circle cx="25.2" cy="24.5" r="2.2" fill="var(--brand-ink, #fff)"></circle></svg>';
  }
  function t(key, vars) { return I.t(state.lang, key, vars); }
  function catName(id) { return I.categoryName(state.lang, id); }
  function merchantName(id) { return I.merchantName(state.lang, id); }
  function locale() { return I.LOCALE_TAGS[state.lang] || "en-US"; }
  function fmtCount(number) { return new Intl.NumberFormat(locale()).format(number); }

  const CURRENCY_DIGITS = { JPY: 0, KRW: 0 };
  function fmtMoneyRaw(minor, currencyCode) {
    const code = currencyCode || M.BASE_CURRENCY;
    const digits = Object.prototype.hasOwnProperty.call(CURRENCY_DIGITS, code) ? CURRENCY_DIGITS[code] : 2;
    const major = minor / Math.pow(10, digits);
    const formatter = new Intl.NumberFormat(locale(), {
      style: "currency", currency: code, currencyDisplay: "narrowSymbol",
      minimumFractionDigits: digits, maximumFractionDigits: digits
    });
    return (major < 0 ? "−" : "") + formatter.format(Math.abs(major));
  }
  function visibility() {
    if (state.screen === "share") return M.privacyPolicy("share", state.share);
    return M.privacyPolicy(state.hideAmounts ? "reportHidden" : "report");
  }
  function money(minor, currencyCode) {
    if (!visibility().amounts) return MASK;
    return fmtMoneyRaw(minor, currencyCode);
  }
  function moneyDelta(minor, currencyCode) {
    if (!visibility().amounts) return MASK;
    if (minor > 0) return "+" + fmtMoneyRaw(minor, currencyCode);
    if (minor < 0) return "−" + fmtMoneyRaw(Math.abs(minor), currencyCode);
    return fmtMoneyRaw(0, currencyCode);
  }
  function percent(value, signed) {
    if (value === null || value === undefined) return "";
    if (!visibility().percents) return MASK;
    let text = Math.abs(value).toFixed(1) + "%";
    if (signed) {
      if (value > 0) text = "+" + text;
      if (value < 0) text = "−" + text;
    } else if (value < 0) {
      text = "−" + text;
    }
    return text;
  }
  function count(value) {
    return visibility().counts ? fmtCount(value) : MASK;
  }

  function dateFromDS(ds) {
    const p = String(ds).split("-").map(Number);
    return new Date(Date.UTC(p[0], p[1] - 1, p[2]));
  }
  function fmtDate(ds, options) {
    return new Intl.DateTimeFormat(locale(), Object.assign({ timeZone: "UTC" }, options)).format(dateFromDS(ds));
  }
  function formatPeriodTitle(kind, key) {
    if (kind === "month") {
      const p = M.parseMonthKey(key);
      return new Intl.DateTimeFormat(locale(), { year: "numeric", month: "long", timeZone: "UTC" }).format(new Date(Date.UTC(p.year, p.month - 1, 1)));
    }
    return new Intl.DateTimeFormat(locale(), { year: "numeric", timeZone: "UTC" }).format(new Date(Date.UTC(Number(key), 0, 1)));
  }
  function formatMonthOnly(month) {
    return new Intl.DateTimeFormat(locale(), { month: "long", timeZone: "UTC" }).format(new Date(Date.UTC(2024, month - 1, 1)));
  }
  function formatMonthShort(month) {
    return (I.MONTHS_SHORT[state.lang] || I.MONTHS_SHORT.en)[month - 1];
  }
  function formatMonthDay(ds) { return fmtDate(ds, { month: "short", day: "numeric" }); }
  function formatFullDate(ds) { return fmtDate(ds, { month: "short", day: "numeric", year: "numeric" }); }
  function formatDateRange(start, end) { return formatMonthDay(start) + " – " + formatMonthDay(end); }
  function formatShortPeriod(kind, key) {
    if (kind === "month") {
      const p = M.parseMonthKey(key);
      return formatMonthOnly(p.month);
    }
    return formatPeriodTitle("year", key);
  }

  function joinList(parts) {
    if (parts.length <= 1) return parts.join("");
    try {
      return new Intl.ListFormat(locale(), { style: "short", type: "conjunction" }).format(parts);
    } catch (error) {
      return parts.join(state.lang === "en" ? ", " : "、");
    }
  }
  function joinSentences(parts) {
    const cleaned = parts.filter(Boolean);
    return cleaned.join(state.lang === "en" ? " " : "");
  }

  function selectedKey() { return state.kind === "month" ? state.monthKey : String(state.year); }
  function snapshotFor(kind, key) { return M.snapshot(state.scenario, kind, key); }
  function currentSnapshot() { return snapshotFor(state.kind, selectedKey()); }
  function defaultSnapshot() { return snapshotFor("month", M.getDefaultSelection(state.scenario).month); }
  function defaultYearSnapshot() { return snapshotFor("year", String(M.getDefaultSelection(state.scenario).year)); }

  function oneOf(value, allowed, fallback) { return allowed.indexOf(value) !== -1 ? value : fallback; }
  function validYear(value) { return M.validYear(value); }

  function readQueryState() {
    const p = new URLSearchParams(window.location.search);
    const scenario = oneOf(p.get("scenario"), M.SCENARIOS, "complete");
    const kind = oneOf(p.get("kind"), VALID_KINDS, "month");
    const defaults = M.getDefaultSelection(scenario);
    let screen = oneOf(p.get("screen"), VALID_SCREENS, "home");
    const entryOrigin = oneOf(p.get("entryOrigin"), ["entry-stats", "entry-me"], "entry-stats");
    const shareReturn = "home";
    return {
      scenario,
      lang: oneOf(p.get("lang"), VALID_LANGS, "zh-Hans"),
      theme: oneOf(p.get("theme"), VALID_THEMES, "light"),
      textSize: oneOf(p.get("text"), VALID_TEXT, "normal"),
      screen,
      entryOrigin,
      kind,
      monthKey: M.isValidMonthKey(p.get("month")) ? p.get("month") : defaults.month,
      year: validYear(p.get("year")) ? Number(p.get("year")) : defaults.year,
      hideAmounts: p.get("hidden") === "1",
      evidenceOpen: { main: p.get("evidence") === "main", streak: p.get("evidence") === "streak" },
      billContext: null,
      billSelectedKey: null,
      billReturnScreen: "home",
      returnScroll: 0,
      returnFocusKey: null,
      shareReturn,
      share: {
        includeAmounts: p.get("shareAmounts") === "1",
        includeCategories: p.get("shareCategories") === "1",
        includeBrand: p.get("shareBrand") === "1"
      }
    };
  }

  function makeMainBillContext(snapshot, categoryId) {
    if (!snapshot.comparison) return null;
    return {
      categoryId,
      kind: snapshot.kind,
      keys: [snapshot.key, snapshot.comparison.previousRange.key],
      source: "main"
    };
  }

  function makeStreakBillContext(snapshot, categoryId, initialKey) {
    const streak = snapshot.streakInsight;
    if (!streak || streak.status !== "reported" || streak.categoryId !== categoryId) return null;
    return {
      categoryId,
      kind: "month",
      keys: streak.months.slice(),
      source: "streak",
      initialKey: initialKey || streak.months[streak.months.length - 1]
    };
  }

  function hydrateBillContextFromQuery(p) {
    if (state.screen !== "bills") return;
    const categoryId = p.get("category");
    if (!categoryId) { state.screen = "home"; return; }
    const snap = currentSnapshot();
    const source = p.get("billSource") === "streak" ? "streak" : "main";
    const ctx = source === "streak"
      ? makeStreakBillContext(snap, categoryId, p.get("billKey"))
      : makeMainBillContext(snap, categoryId);
    if (!ctx) { state.screen = "home"; return; }
    state.billContext = ctx;
    state.billSelectedKey = oneOf(p.get("billKey"), ctx.keys, ctx.keys[0]);
  }

  function applyStateToDocument(snapshot) {
    document.documentElement.lang = state.lang;
    document.documentElement.dataset.theme = state.theme;
    document.documentElement.dataset.text = state.textSize;
    if (els.phoneScreen) {
      els.phoneScreen.dataset.theme = state.theme;
      const showTabs = state.screen === "entry-stats" || state.screen === "entry-me";
      els.phoneScreen.dataset.tabs = showTabs ? "true" : "false";
    }
    if (els.appRoot) els.appRoot.className = "app-root" + (state.textSize === "large" ? " text-large" : "");
    document.title = "Personal Ledger · " + screenDocumentTitle(snapshot);
  }

  function screenDocumentTitle(snapshot) {
    if (state.screen === "entry-stats") return t("analyticsTitle");
    if (state.screen === "entry-me") return t("meTitle");
    if (state.screen === "share") return t("shareTitle");
    if (state.screen === "bills" && state.billContext) return t("billsTitle", { category: catName(state.billContext.categoryId) });
    return formatPeriodTitle(snapshot.kind, snapshot.key) + " · " + t(snapshot.kind === "month" ? "kickerMonth" : "kickerYear");
  }

  function updateURL() {
    const q = new URLSearchParams();
    q.set("scenario", state.scenario);
    q.set("lang", state.lang);
    q.set("theme", state.theme);
    q.set("text", state.textSize);
    q.set("screen", state.screen);
    q.set("entryOrigin", state.entryOrigin);
    q.set("kind", state.kind);
    q.set("month", state.monthKey);
    q.set("year", String(state.year));
    if (state.hideAmounts) q.set("hidden", "1");
    if (state.evidenceOpen.main) q.set("evidence", "main");
    else if (state.evidenceOpen.streak) q.set("evidence", "streak");
    if (state.screen === "bills" && state.billContext) {
      q.set("category", state.billContext.categoryId);
      q.set("billSource", state.billContext.source);
      q.set("billKey", state.billSelectedKey || state.billContext.keys[0]);
    }
    if (state.screen === "share") {
      q.set("shareReturn", state.shareReturn);
      q.set("shareAmounts", state.share.includeAmounts ? "1" : "0");
      q.set("shareCategories", state.share.includeCategories ? "1" : "0");
      q.set("shareBrand", state.share.includeBrand ? "1" : "0");
    }
    try {
      window.history.replaceState(null, "", window.location.pathname + "?" + q.toString());
    } catch (error) {
      // file:// browsers may restrict history changes.
    }
  }

  function labScenarioLabel(scenario) {
    return ({
      complete: "完整数据 · 2024–2026",
      unconverted: "完整数据 + 未换算",
      unconvertedOnly: "仅未换算 · 无计入数据",
      sparse: "数据不足 · 只有一笔",
      empty: "无账单"
    })[scenario] || scenario;
  }

  function updateLab() {
    const snapshot = currentSnapshot();
    qsa("[data-lab]").forEach(function (button) {
      const key = button.dataset.lab;
      let active = false;
      if (key === "theme") active = button.dataset.value === state.theme;
      if (key === "text") active = button.dataset.value === state.textSize;
      button.setAttribute("aria-pressed", active ? "true" : "false");
      button.classList.toggle("is-active", active);
    });
    if (els.labScenario) els.labScenario.value = state.scenario;
    if (els.labLanguage) els.labLanguage.value = state.lang;
    if (els.labReadPeriod) els.labReadPeriod.textContent = formatPeriodTitle(state.kind, selectedKey());
    if (els.labReadScenario) els.labReadScenario.textContent = labScenarioLabel(state.scenario);
    if (els.labReadPrivacy) els.labReadPrivacy.textContent = state.hideAmounts ? "报告隐藏金额" : "正常查看";
    if (els.labReadState) {
      if (state.screen === "entry-stats") els.labReadState.textContent = "统计页入口";
      else if (state.screen === "entry-me") els.labReadState.textContent = "我的页入口";
      else if (state.screen === "bills") els.labReadState.textContent = "相关账单 · " + catName(state.billContext.categoryId);
      else if (state.screen === "share") els.labReadState.textContent = "分享预览 · P4.4 研究";
      else els.labReadState.textContent = state.evidenceOpen.main || state.evidenceOpen.streak ? "首页 · 依据已展开" : "首页";
    }
  }

  function showToast(text) {
    if (!els.toast) return;
    els.toast.textContent = text;
    els.toast.classList.add("is-visible");
    window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(function () { els.toast.classList.remove("is-visible"); }, 2800);
  }

  let initDone = false;
  function init() {
    if (initDone) return;
    initDone = true;
    els.phoneScreen = document.getElementById("phoneScreen");
    els.appRoot = document.getElementById("appRoot");
    els.tabRoot = document.getElementById("tabRoot");
    els.sheetRoot = document.getElementById("sheetRoot");
    els.toast = document.getElementById("toast");
    els.labScenario = document.getElementById("labScenario");
    els.labLanguage = document.getElementById("labLanguage");
    els.labReadPeriod = document.getElementById("labReadPeriod");
    els.labReadScenario = document.getElementById("labReadScenario");
    els.labReadPrivacy = document.getElementById("labReadPrivacy");
    els.labReadState = document.getElementById("labReadState");
    const query = new URLSearchParams(window.location.search);
    Object.assign(state, readQueryState());
    hydrateBillContextFromQuery(query);
    bindEvents();
    commit({ focusHeading: false });
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();

  window.P4_APP = {
    getState: function () { return JSON.parse(JSON.stringify(state)); },
    snapshot: function () { return currentSnapshot(); },
    commit: commit
  };

  function iconButton(action, iconName, label, focusKey, pressed) {
    return '<button type="button" class="icon-button' + (pressed ? " is-pressed" : "") + '" data-action="' + action + '" data-focus-key="' + focusKey + '"' +
      (pressed === undefined ? "" : ' aria-pressed="' + (pressed ? "true" : "false") + '"') +
      ' aria-label="' + label + '">' + icon(iconName, 21) + "</button>";
  }

  function statusPill(snapshot) {
    const text = snapshot.isComplete ? t("statusComplete") : t("statusThrough", { date: formatMonthDay(snapshot.asOf) });
    return '<span class="status-pill' + (snapshot.isComplete ? "" : " status-pill-open") + '">' + text + "</span>";
  }

  function kindSwitchHTML() {
    return (
      '<fieldset class="segmented kind-switch">' +
      '<legend class="visually-hidden">' + t("periodMonth") + " / " + t("periodYear") + "</legend>" +
      '<label class="seg-option"><input type="radio" name="review-kind" value="month" data-change="kind" data-focus-key="kind-month"' + (state.kind === "month" ? " checked" : "") + '><span>' + t("periodMonth") + "</span></label>" +
      '<label class="seg-option"><input type="radio" name="review-kind" value="year" data-change="kind" data-focus-key="kind-year"' + (state.kind === "year" ? " checked" : "") + '><span>' + t("periodYear") + "</span></label>" +
      "</fieldset>"
    );
  }

  function previousKeyFor(kind, key) {
    return kind === "month" ? M.shiftMonthKey(key, -1) : String(Number(key) - 1);
  }
  function nextKeyFor(kind, key) {
    return kind === "month" ? M.shiftMonthKey(key, 1) : String(Number(key) + 1);
  }
  function canGoPrevious(kind, key) {
    return kind === "month" ? key > M.PERIOD_MIN_MONTH : Number(key) > M.PERIOD_MIN_YEAR;
  }
  function canGoNext(kind, key) {
    return kind === "month" ? key < M.PERIOD_MAX_MONTH : Number(key) < M.PERIOD_MAX_YEAR;
  }

  function reportTopbar(snapshot) {
    const shareButton = snapshot.state === "ready"
      ? iconButton("open-share", "share", t("shareResearch"), "open-share")
      : "";
    return (
      '<header class="report-top">' +
      iconButton("back", "chevronLeft", t("back"), "back") +
      '<div class="top-actions">' +
      iconButton("toggle-amounts", state.hideAmounts ? "eyeOff" : "eye", t(state.hideAmounts ? "showAmounts" : "hideAmounts"), "toggle-amounts", state.hideAmounts) +
      shareButton +
      "</div></header>"
    );
  }

  function reportHeaderHTML(snapshot) {
    const kind = snapshot.kind;
    const key = snapshot.key;
    const hasPrev = canGoPrevious(kind, key);
    const hasNext = canGoNext(kind, key);
    const prevLabel = hasPrev ? t("previousNamed", { period: formatPeriodTitle(kind, previousKeyFor(kind, key)) }) : t("noEarlier");
    const nextLabel = hasNext ? t("nextNamed", { period: formatPeriodTitle(kind, nextKeyFor(kind, key)) }) : t("noLater");
    return (
      '<header class="report-head">' +
      '<p class="eyebrow">' + t(kind === "month" ? "kickerMonth" : "kickerYear") + "</p>" +
      '<div class="period-nav-row">' +
      '<button type="button" class="period-arrow" data-action="prev" data-focus-key="prev" ' + (hasPrev ? "" : "disabled") + ' aria-label="' + prevLabel + '">' + icon("chevronLeft", 22) + "</button>" +
      '<h1 class="period-title" tabindex="-1" data-focus-heading>' + formatPeriodTitle(kind, key) + "</h1>" +
      '<button type="button" class="period-arrow" data-action="next" data-focus-key="next" ' + (hasNext ? "" : "disabled") + ' aria-label="' + nextLabel + '">' + icon("chevronRight", 22) + "</button>" +
      "</div>" +
      '<div class="report-controls">' + kindSwitchHTML() + statusPill(snapshot) + "</div>" +
      "</header>"
    );
  }

  function noticeHTML(kind, title, body) {
    return (
      '<aside class="notice notice-' + kind + '">' +
      '<span class="notice-icon">' + icon("info", 18) + "</span>" +
      "<div><strong>" + title + "</strong><p>" + body + "</p></div>" +
      "</aside>"
    );
  }

  function periodNoticesHTML(snapshot) {
    let html = "";
    if (!snapshot.isComplete) {
      html += noticeHTML("warn", t(snapshot.kind === "month" ? "incompleteMonthTitle" : "incompleteYearTitle", { date: formatMonthDay(snapshot.asOf) }), t(snapshot.kind === "month" ? "incompleteMonthBody" : "incompleteYearBody"));
    } else if (snapshot.comparisonReason === "previousNoRecords") {
      html += noticeHTML("info", t("noInsightTitle"), t("noPrevious"));
    } else if (snapshot.comparisonReason === "insufficientHistory") {
      html += noticeHTML("info", t("noInsightTitle"), t("insufficientHistory", { date: formatFullDate(snapshot.ledgerEarliest) }));
    }
    if (state.hideAmounts) {
      html += '<p class="privacy-banner">' + icon("eyeOff", 16) + "<span>" + t("amountsHiddenBanner") + "</span></p>";
    }
    return html;
  }

  function summaryStripHTML(snapshot, includeExpense) {
    const totals = snapshot.totals;
    const expenseBlock = includeExpense
      ? '<div><span>' + t("summaryExpense") + "</span><strong>" + (totals.expenseMinor > 0 ? "−" : "") + money(totals.expenseMinor) + "</strong></div>"
      : "";
    return (
      '<div class="summary-strip">' +
      '<div><span>' + t("summaryIncome") + "</span><strong>" + money(totals.incomeMinor) + "</strong></div>" +
      expenseBlock +
      '<div><span>' + t("summaryNet") + "</span><strong" + (totals.netMinor < 0 ? ' class="negative"' : "") + ">" + money(totals.netMinor) + "</strong></div>" +
      "</div>"
    );
  }

  function unconvertedHTML(snapshot) {
    if (!snapshot.unconverted.length) return "";
    let items = "";
    snapshot.unconverted.forEach(function (row) {
      items += "<li><span>" + t(row.type === "income" ? "typeIncome" : "typeExpense") + "</span><strong>" + money(row.amountMinor, row.currency) + "</strong><small>" + row.currency + " · " + count(row.count) + " " + t("recordsUnit") + "</small></li>";
    });
    return (
      '<section class="unconverted-block" aria-labelledby="unconvertedTitle">' +
      '<div class="section-heading"><h3 id="unconvertedTitle">' + t("unconvertedTitle") + "</h3></div>" +
      '<p class="section-note">' + t("unconvertedBody") + "</p>" +
      '<ul class="unconverted-list">' + items + "</ul>" +
      "</section>"
    );
  }

  function emptyGlyph() {
    return (
      '<svg class="empty-glyph" viewBox="0 0 160 110" role="img" aria-label="' + t("emptyNote") + '">' +
      '<rect x="30" y="14" width="100" height="82" rx="14" fill="none" stroke="currentColor" stroke-width="2.2"></rect>' +
      '<path d="M48 38h64M48 55h42M48 72h27" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"></path>' +
      '<circle cx="113" cy="75" r="4" fill="currentColor"></circle>' +
      "</svg>"
    );
  }

  function categoryRowIcon(categoryId) {
    const meta = M.CATEGORY_META[categoryId] || { icon: "info", color: "#8C8580" };
    return '<span class="category-icon" style="--cat-color:' + meta.color + ";--cat-bg:" + meta.color + '22" aria-hidden="true">' + icon(meta.icon, 19) + "</span>";
  }

  function stateBlockHTML(snapshot) {
    const kindKey = snapshot.kind;
    if (snapshot.state === "empty") {
      return (
        '<section class="state-block empty-state">' +
        emptyGlyph() +
        "<h2>" + t(kindKey === "month" ? "emptyMonthTitle" : "emptyYearTitle") + "</h2>" +
        '<p class="state-copy">' + t("emptyBody") + "</p>" +
        '<button type="button" class="btn-primary" data-action="prototype-only" data-focus-key="empty-add">' + t("emptyAction") + "</button>" +
        '<p class="state-note">' + t("emptyNote") + "</p></section>"
      );
    }
    if (snapshot.state === "unconvertedOnly") {
      return (
        '<section class="state-block">' +
        '<span class="state-symbol">' + icon("globe", 27) + "</span>" +
        "<h2>" + t("unconvertedOnlyTitle") + "</h2>" +
        '<p class="state-copy">' + t("unconvertedOnlyBody", { count: count(snapshot.totals.unconvertedCount) }) + "</p>" +
        unconvertedHTML(snapshot) +
        "</section>"
      );
    }
    if (snapshot.state === "single") {
      const only = snapshot.maxExpense;
      const singleFact = only
        ? '<div class="single-fact">' + categoryRowIcon(only.categoryId) +
          '<div class="single-fact-copy"><span>' + catName(only.leafCategoryId || only.categoryId) + (only.merchantKey ? " · " + merchantName(only.merchantKey) : "") + "</span><strong>" + money(only.amountMinor) + "</strong><small>" + formatFullDate(only.date) + "</small></div></div>"
        : "";
      return (
        '<section class="state-block single-state">' +
        "<h2>" + t(kindKey === "month" ? "singleMonthTitle" : "singleYearTitle") + "</h2>" +
        '<p class="state-copy">' + t("singleBody") + "</p>" + singleFact +
        summaryStripHTML(snapshot, true) +
        '<p class="state-note">' + t("singleEmptyNote") + "</p>" +
        '<button type="button" class="btn-primary" data-action="prototype-only" data-focus-key="single-add">' + t("emptyAction") + "</button>" +
        "</section>"
      );
    }
    if (snapshot.state === "ready" && snapshot.totals.expenseMinor === 0) {
      return (
        '<section class="state-block no-expense-state">' +
        "<h2>" + t("noExpenseTitle") + "</h2>" +
        '<p class="state-copy">' + t("noExpenseBody") + "</p>" +
        summaryStripHTML(snapshot, false) +
        "</section>"
      );
    }
    return "";
  }

  function sourcePhrase(rows) {
    return joinList(rows.map(function (row) {
      return catName(row.categoryId) + " " + moneyDelta(row.deltaMinor);
    }));
  }

  function primaryInsightText(snapshot) {
    const insight = snapshot.primaryInsight;
    if (!insight || insight.status === "unavailable") return null;
    const kind = snapshot.kind;
    if (insight.status === "previousZero") {
      return {
        title: t(kind === "month" ? "previousZeroMonthTitle" : "previousZeroYearTitle"),
        body: t(kind === "month" ? "previousZeroMonthBody" : "previousZeroYearBody", {
          amount: money(insight.total.currentMinor)
        })
      };
    }
    if (insight.status === "noReportableChange") {
      return {
        title: t(kind === "month" ? "noReportableMonthTitle" : "noReportableYearTitle"),
        body: t("noReportableBody", { threshold: money(M.REPORTABLE_EPSILON_MINOR) })
      };
    }
    const rows = insight.categoryChanges;
    const mainRows = rows.filter(function (row) { return insight.mainSourceIds.indexOf(row.categoryId) !== -1; });
    const offsetRows = rows.filter(function (row) { return insight.offsetIds.indexOf(row.categoryId) !== -1; });
    let titleKey;
    if (insight.direction === "increase") titleKey = kind === "month" ? "primaryIncreaseMonth" : "primaryIncreaseYear";
    else if (insight.direction === "decrease") titleKey = kind === "month" ? "primaryDecreaseMonth" : "primaryDecreaseYear";
    else titleKey = Math.abs(insight.total.deltaMinor) === 0
      ? (kind === "month" ? "primaryFlatMonth" : "primaryFlatYear")
      : (kind === "month" ? "primaryNearFlatMonth" : "primaryNearFlatYear");
    const title = t(titleKey, { amount: money(Math.abs(insight.total.deltaMinor)) });
    const bodyParts = [];
    if (insight.direction === "increase") bodyParts.push(t("sourceLeadIncrease", { sources: sourcePhrase(mainRows) }));
    else if (insight.direction === "decrease") bodyParts.push(t("sourceLeadDecrease", { sources: sourcePhrase(mainRows) }));
    else bodyParts.push(t("sourceLeadFlat", { sources: sourcePhrase(mainRows) }));
    if (offsetRows.length) bodyParts.push(t("offsetLead", { sources: sourcePhrase(offsetRows) }));
    if (insight.otherNetMinor !== 0) bodyParts.push(t("insightOtherNet", { amount: moneyDelta(insight.otherNetMinor) }));
    return { title: title, body: joinSentences(bodyParts) };
  }

  function evidenceToggleKey(key) {
    return key === "main" ? "toggle-evidence-main" : "toggle-evidence-streak";
  }

  function mainEvidenceHTML(snapshot) {
    const insight = snapshot.primaryInsight;
    if (!insight || insight.status === "unavailable") return "";
    const c = snapshot.comparison;
    let html = '<section class="evidence-panel" id="main-evidence" aria-labelledby="main-evidence-title">';
    html += '<div class="evidence-title-row"><h3 id="main-evidence-title">' + t("evidenceTitle") + '</h3><span class="evidence-formula-tag">M15–M17</span></div>';
    if (c) {
      const percentText = insight.total.percent !== null && insight.total.percent !== undefined
        ? t("evidencePercentSuffix", { percent: percent(insight.total.percent, true) })
        : "";
      html += '<p class="evidence-total-line">' + t("evidenceTotalLine", {
        previous: money(insight.total.previousMinor),
        current: money(insight.total.currentMinor),
        delta: moneyDelta(insight.total.deltaMinor)
      }) + percentText + "</p>";
      html += '<p class="evidence-formula">' + t("evidenceRule") + "</p>";
      if (insight.categoryChanges && insight.categoryChanges.some(function (row) { return row.deltaMinor !== 0; })) {
        html += '<ul class="evidence-change-list">';
        insight.categoryChanges.filter(function (row) { return row.deltaMinor !== 0; }).forEach(function (row) {
          let detail;
          if (row.previousMinor === 0) {
            detail = t("sourceNoRecordPrev") + " · " + t("currentLabel") + " " + money(row.currentMinor);
          } else if (row.currentMinor === 0) {
            detail = t("sourceNoRecordCurrent") + " · " + t("previousLabel") + " " + money(row.previousMinor);
          } else {
            detail = money(row.previousMinor) + " → " + money(row.currentMinor);
            if (row.percent !== null) detail += " · " + percent(row.percent, true);
          }
          html += '<li><strong>' + catName(row.categoryId) + "</strong><span>" + detail + "</span></li>";
        });
        html += "</ul>";
      }
    } else {
      html += '<p class="evidence-total-line">' + t("expenseLabel") + " · " + money(snapshot.totals.expenseMinor) + "</p>";
    }
    html += '<p class="evidence-note">' + t("evidenceThresholdNote", { threshold: money(M.REPORTABLE_EPSILON_MINOR) }) + "</p>";
    if (c && (c.previousUnconvertedCount > 0 || snapshot.totals.unconvertedCount > 0)) {
      html += '<p class="evidence-note">' + t("evidenceUnconvertedBoth", { current: count(snapshot.totals.unconvertedCount), previous: count(c.previousUnconvertedCount) }) + "</p>";
    }
    html += countDefinitionHTML(snapshot);
    html += '<p class="evidence-note">' + t("formulaSource") + "</p></section>";
    return html;
  }

  function countDefinitionHTML(snapshot) {
    const totals = snapshot.totals;
    const pairs = [
      [t("countAll"), totals.allRecordCount],
      [t("countIncluded"), totals.includedRecordCount],
      [t("countExpense"), totals.expenseCount],
      [t("countIncome"), totals.incomeCount],
      [t("countUnconverted"), totals.unconvertedCount],
      [t("countDays"), snapshot.recordDayCount]
    ];
    let html = '<div class="count-definition"><h4>' + t("countDefinitionTitle") + '</h4><dl>';
    pairs.forEach(function (pair) {
      html += "<div><dt>" + pair[0] + "</dt><dd>" + count(pair[1]) + "</dd></div>";
    });
    html += '</dl><p class="evidence-note">' + t("countDefinitionNote") + "</p></div>";
    return html;
  }

  function changeSourcesHTML(snapshot) {
    const insight = snapshot.primaryInsight;
    if (!insight || insight.status !== "reported") return "";
    const ids = Array.from(new Set(insight.mainSourceIds.concat(insight.offsetIds)));
    const rows = insight.categoryChanges.filter(function (row) { return ids.indexOf(row.categoryId) !== -1; });
    let list = "";
    rows.forEach(function (row) {
      let detail;
      if (row.previousMinor === 0) detail = t("sourceNoRecordPrev") + " · " + t("currentLabel") + " " + money(row.currentMinor);
      else if (row.currentMinor === 0) detail = t("sourceNoRecordCurrent") + " · " + t("previousLabel") + " " + money(row.previousMinor);
      else {
        detail = money(row.previousMinor) + " → " + money(row.currentMinor);
        if (row.percent !== null) detail += " · " + percent(row.percent, true);
      }
      list += (
        '<li class="source-row">' +
        categoryRowIcon(row.categoryId) +
        '<div class="source-main"><div class="source-heading"><span class="source-name">' + catName(row.categoryId) + '</span><strong class="source-delta">' + moneyDelta(row.deltaMinor) + "</strong></div>" +
        '<p class="source-detail">' + detail + '</p><p class="source-counts">' + t("sourceCounts", { current: count(row.currentCount), previous: count(row.previousCount) }) + "</p></div>" +
        '<button type="button" class="text-button small source-bill-button" data-action="open-bills" data-category="' + row.categoryId + '" data-source="main" data-focus-key="bill-main-' + row.categoryId + '" aria-label="' + t("viewBillsAria", { category: catName(row.categoryId) }) + '">' + t("viewBills") + "</button>" +
        "</li>"
      );
    });
    const rest = insight.otherNetMinor !== 0
      ? '<p class="source-other-line">' + t("othersSource") + " <strong>" + moneyDelta(insight.otherNetMinor) + "</strong></p>"
      : "";
    return (
      '<section class="sources-section" aria-labelledby="sources-title">' +
      '<div class="section-heading"><h2 id="sources-title">' + t("sectionChanges") + "</h2></div>" +
      '<p class="section-note">' + t("sectionChangesNote") + "</p>" +
      '<ul class="source-list">' + list + "</ul>" + rest +
      "</section>"
    );
  }

  function streakBlockHTML(snapshot) {
    if (snapshot.kind !== "month") return "";
    const s = snapshot.streakInsight;
    if (!s || s.status !== "reported") return "";
    const startKey = s.months[0];
    const endKey = s.months[s.months.length - 1];
    const start = formatPeriodTitle("month", startKey);
    const end = formatPeriodTitle("month", endKey);
    const isDown = s.direction === "decrease";
    const title = t(isDown ? "streakDecreaseTitle" : "streakIncreaseTitle", {
      category: catName(s.categoryId), count: count(s.changes)
    });
    const body = t(isDown ? "streakDecreaseBody" : "streakIncreaseBody", {
      start: start, end: end, months: count(s.months.length),
      from: money(s.values[0]), to: money(s.values[s.values.length - 1])
    });
    let monthButtons = "";
    s.months.forEach(function (key, index) {
      const p = M.parseMonthKey(key);
      const label = formatShortPeriod("month", key);
      monthButtons += (
        '<li class="streak-month">' +
        '<button type="button" class="streak-month-button" data-action="open-bills" data-category="' + s.categoryId + '" data-source="streak" data-bill-key="' + key + '" data-focus-key="bill-streak-' + key + '" aria-label="' + t("viewBillsMonthAria", { month: formatPeriodTitle("month", key), category: catName(s.categoryId) }) + '">' +
        '<span class="streak-month-label">' + label + "</span>" +
        '<strong class="streak-month-amount">' + money(s.values[index]) + "</strong>" +
        '<span class="streak-month-link">' + t("viewBills") + " →</span>" +
        "</button></li>"
      );
    });
    let evidence = "";
    if (state.evidenceOpen.streak) {
      evidence = (
        '<div class="evidence-panel streak-evidence" id="streak-evidence">' +
        '<p class="evidence-total-line">' + t(isDown ? "streakEvidenceDown" : "streakEvidenceUp", {
          months: count(s.months.length), changes: count(s.changes)
        }) + "</p>" +
        '<p class="evidence-note">' + t("streakEvidenceMonths") + "</p>" +
        '<ul class="streak-value-list">' +
        s.months.map(function (key, index) {
          return "<li><span>" + formatShortPeriod("month", key) + "</span><strong>" + money(s.values[index]) + "</strong><small>" + count(s.counts[index]) + " " + t("recordsUnit") + "</small></li>";
        }).join("") +
        "</ul></div>"
      );
    }
    return (
      '<section class="streak-block" aria-labelledby="streak-title">' +
      '<div class="section-heading"><p class="eyebrow">' + t("streakKicker") + '</p><h2 id="streak-title">' + title + "</h2></div>" +
      '<p class="streak-body">' + body + "</p>" +
      '<ol class="streak-months">' + monthButtons + "</ol>" +
      '<button type="button" class="text-button small" data-action="toggle-evidence" data-evidence="streak" data-focus-key="' + evidenceToggleKey("streak") + '" aria-expanded="' + (state.evidenceOpen.streak ? "true" : "false") + '" aria-controls="streak-evidence">' +
      t(state.evidenceOpen.streak ? "hideEvidence" : "viewEvidence") + "</button>" + evidence +
      "</section>"
    );
  }

  function yearChartHTML(snapshot) {
    if (!visibility().chartValues) {
      return '<div class="chart-hidden"><span aria-hidden="true">' + icon("eyeOff", 20) + "</span>" + t("chartHidden") + "</div>";
    }
    const monthly = snapshot.monthly;
    if (!monthly || monthly.length !== 12) return "";
    const max = Math.max(1, Math.max.apply(null, monthly.map(function (m) { return Math.max(m.incomeMinor, m.expenseMinor); }))) * 1.08;
    const base = 119;
    const chartHeight = 99;
    const plotLeft = 30;
    const group = (328 - plotLeft) / 12;
    let svg = '<svg class="year-chart-svg" viewBox="0 0 328 152" role="img" aria-label="' + t("chartFigLabel") + '" aria-describedby="year-chart-caption">';
    svg += '<g aria-hidden="true">';
    for (let grid = 0; grid < 3; grid += 1) {
      const y = base - (chartHeight * grid) / 2;
      svg += '<line x1="' + plotLeft + '" y1="' + y.toFixed(1) + '" x2="326" y2="' + y.toFixed(1) + '" class="chart-grid-line"></line>';
    }
    monthly.forEach(function (monthData, index) {
      const x = plotLeft + index * group + group / 2;
      const label = formatMonthShort(monthData.month);
      if (!monthData.hasAny || !monthData.hasEligible) {
        svg += '<line x1="' + (x - 5).toFixed(1) + '" y1="' + base + '" x2="' + (x + 5).toFixed(1) + '" y2="' + base + '" class="chart-no-record"></line>';
      } else {
        const incomeHeight = Math.max(1, (monthData.incomeMinor / max) * chartHeight);
        const expenseHeight = Math.max(1, (monthData.expenseMinor / max) * chartHeight);
        svg += '<rect x="' + (x - 9).toFixed(1) + '" y="' + (base - incomeHeight).toFixed(1) + '" width="7.5" height="' + incomeHeight.toFixed(1) + '" rx="1.6" class="chart-bar-income"></rect>';
        svg += '<rect x="' + (x + 1.5).toFixed(1) + '" y="' + (base - expenseHeight).toFixed(1) + '" width="7.5" height="' + expenseHeight.toFixed(1) + '" rx="1.6" class="chart-bar-expense"></rect>';
      }
      svg += '<text x="' + x.toFixed(1) + '" y="146" text-anchor="middle" class="chart-month-label">' + label + "</text>";
    });
    svg += '<text x="3" y="' + (base - chartHeight + 4).toFixed(1) + '" class="chart-scale-label">' + money(Math.round(max)) + "</text>";
    svg += '<text x="3" y="' + (base - 2) + '" class="chart-scale-label">' + money(0) + "</text>";
    svg += "</g></svg>";
    const caption = snapshot.isComplete ? t("chartCaption") : t("chartCaptionIncomplete", { date: formatMonthDay(snapshot.asOf) });
    const tableRows = monthly.map(function (monthData) {
      const monthLabel = formatPeriodTitle("month", monthData.key);
      let incomeText;
      let expenseText;
      if (!monthData.hasAny) {
        incomeText = t("chartTableNoRecord");
        expenseText = t("chartTableNoRecord");
      } else if (!monthData.hasEligible) {
        incomeText = t("chartTableNoEligible");
        expenseText = t("chartTableNoEligible");
      } else {
        incomeText = money(monthData.incomeMinor);
        expenseText = money(monthData.expenseMinor);
      }
      return '<tr><th scope="row">' + monthLabel + "</th><td>" + incomeText + "</td><td>" + expenseText + "</td></tr>";
    }).join("");
    return (
      '<figure class="year-chart">' +
      '<div class="chart-legend"><span><i class="legend-swatch income"></i>' + t("incomeLabel") + '</span><span><i class="legend-swatch expense"></i>' + t("expenseLabel") + "</span></div>" +
      svg +
      '<figcaption id="year-chart-caption">' + caption + "</figcaption>" +
      '<details class="chart-table"><summary>' + t("chartTableCaption") + "</summary>" +
      '<table><thead><tr><th scope="col">' + t("chartTableMonth") + '</th><th scope="col">' + t("chartTableIncome") + '</th><th scope="col">' + t("chartTableExpense") + "</th></tr></thead><tbody>" + tableRows + "</tbody></table></details>" +
      "</figure>"
    );
  }

  function leadInsightHTML(snapshot) {
    const primary = snapshot.primaryInsight;
    const view = primaryInsightText(snapshot);
    if (!view) return "";
    let actions = "";
    if (primary.status === "reported" && primary.mainSourceIds.length) {
      const first = primary.mainSourceIds[0];
      actions += '<button type="button" class="text-button small" data-action="open-bills" data-category="' + first + '" data-source="main" data-focus-key="bill-main-lead" aria-label="' + t("viewBillsAria", { category: catName(first) }) + '">' + t("viewRelatedBills") + "</button>";
    }
    actions += '<button type="button" class="text-button small" data-action="toggle-evidence" data-evidence="main" data-focus-key="' + evidenceToggleKey("main") + '" aria-expanded="' + (state.evidenceOpen.main ? "true" : "false") + '" aria-controls="main-evidence">' +
      t(state.evidenceOpen.main ? "hideEvidence" : "viewEvidence") + "</button>";
    return (
      '<section class="lead-insight">' +
      '<p class="eyebrow">' + t("mainInsightKicker") + "</p>" +
      '<h2 class="lead-title">' + view.title + "</h2>" +
      '<p class="lead-copy">' + view.body + "</p>" +
      '<div class="lead-actions">' + actions + "</div>" +
      (state.evidenceOpen.main ? mainEvidenceHTML(snapshot) : "") +
      "</section>"
    );
  }

  function reviewBodyHTML(snapshot) {
    if (snapshot.state !== "ready") {
      return '<div class="review-body">' + stateBlockHTML(snapshot) + unconvertedHTML(snapshot) + '<p class="footnote">' + t("localOnlyFoot") + "</p></div>";
    }
    if (snapshot.totals.expenseMinor === 0) {
      return '<div class="review-body">' + stateBlockHTML(snapshot) + unconvertedHTML(snapshot) + '<p class="footnote">' + t("localOnlyFoot") + "</p></div>";
    }
    const primary = snapshot.primaryInsight;
    let html = '<div class="review-body">';
    html += leadInsightHTML(snapshot);
    if (!primaryInsightText(snapshot)) html += '<p class="insight-absent">' + t("noInsightReady") + "</p>";
    html += summaryStripHTML(snapshot, true);
    html += '<p class="count-line">' + t("includedCountLine", { count: count(snapshot.totals.expenseCount), days: count(snapshot.recordDayCount) }) + "</p>";
    if (snapshot.kind === "year") html += yearChartHTML(snapshot);
    html += changeSourcesHTML(snapshot);
    html += streakBlockHTML(snapshot);
    html += unconvertedHTML(snapshot);
    html += '<p class="footnote">' + t("netNote") + "</p>";
    html += '<p class="footnote">' + t("localOnlyFoot") + "</p>";
    html += "</div>";
    return html;
  }

  function homeScreenHTML(snapshot) {
    const preview = snapshot.kind === "year"
      ? noticeHTML("info", t("yearPreviewTitle"), t("yearPreviewBody"))
      : "";
    return (
      '<div class="app-scroll report-scroll">' +
      reportTopbar(snapshot) + reportHeaderHTML(snapshot) +
      '<div class="report-content">' + preview + periodNoticesHTML(snapshot) + reviewBodyHTML(snapshot) + "</div></div>"
    );
  }

  function billTabLabel(context, key, index) {
    if (context.source === "main") {
      return t(index === 0 ? "billsTabCurrent" : "billsTabPrevious", { period: formatPeriodTitle(context.kind, key) });
    }
    const p = M.parseMonthKey(key);
    const years = new Set(context.keys.map(function (item) { return M.parseMonthKey(item).year; }));
    const prefix = years.size > 1 ? (state.lang === "en" ? String(p.year).slice(-2) + " " : p.year + "年") : "";
    return prefix + formatMonthShort(p.month);
  }

  function billTabsHTML(context) {
    let inputs = "";
    context.keys.forEach(function (key, index) {
      inputs += '<label class="seg-option bill-tab"><input type="radio" name="bill-period" value="' + key + '" data-change="bill-period" data-focus-key="bill-tab-' + key + '"' + (state.billSelectedKey === key ? " checked" : "") + '><span>' + billTabLabel(context, key, index) + "</span></label>";
    });
    return '<fieldset class="segmented bill-period-switch" aria-label="' + t("billsPeriodGroup") + '"><legend class="visually-hidden">' + t("billsPeriodGroup") + "</legend>" + inputs + "</fieldset>";
  }

  function billsScreenHTML(snapshot) {
    const context = state.billContext;
    if (!context) return homeScreenHTML(snapshot);
    if (context.keys.indexOf(state.billSelectedKey) === -1) state.billSelectedKey = context.keys[0];
    const data = M.billsFor(state.scenario, context.categoryId, context.kind, state.billSelectedKey);
    const leafs = (M.CATEGORY_META[context.categoryId] && M.CATEGORY_META[context.categoryId].leaves) || [context.categoryId];
    const leafNames = leafs.map(function (id) { return catName(id); });
    let rows = "";
    data.transactions.forEach(function (tx) {
      rows += (
        '<li class="bill-row">' +
        '<span class="bill-date">' + formatMonthDay(tx.transactionDate) + "</span>" +
        '<span class="bill-main"><strong class="bill-merchant">' + merchantName(tx.merchantKey) + '</strong><small class="bill-leaf">' + catName(tx.categoryId) + "</small></span>" +
        '<strong class="bill-amount">' + money(tx.baseAmountMinor) + "</strong>" +
        "</li>"
      );
    });
    const summary = '<div class="bill-summary"><strong>' + money(data.amountMinor) + '</strong><span>' + t("billsCountAmount", { count: count(data.includedCount) }) + "</span></div>";
    const unconvertedNote = data.snapshot.totals.unconvertedCount > 0
      ? '<p class="section-note">' + t("billsUnconvertedNote", { count: count(data.snapshot.totals.unconvertedCount) }) + "</p>"
      : "";
    return (
      '<div class="app-scroll report-scroll bills-scroll">' +
      '<header class="report-top"><button type="button" class="icon-button" data-action="back" data-focus-key="back" aria-label="' + t("back") + '">' + icon("chevronLeft", 23) + "</button>" +
      '<div class="top-actions">' + iconButton("toggle-amounts", state.hideAmounts ? "eyeOff" : "eye", t(state.hideAmounts ? "showAmounts" : "hideAmounts"), "toggle-amounts", state.hideAmounts) + "</div></header>" +
      '<header class="bills-head"><p class="eyebrow">' + t("billsEyebrow") + '</p><h1 tabindex="-1" data-focus-heading>' + t("billsTitle", { category: catName(context.categoryId) }) + "</h1>" +
      '<p class="bills-sub">' + t("billsSubcategories", { category: catName(context.categoryId), list: joinList(leafNames) }) + "</p></header>" +
      '<div class="bills-controls">' + billTabsHTML(context) + "</div>" +
      '<section class="bills-summary-block" aria-label="' + t("billsTotalLabel") + '">' + summary +
      '<p class="section-note">' + t("billsScopeNote") + "</p>" + unconvertedNote + "</section>" +
      (rows ? '<ol class="bill-list">' + rows + "</ol>" : '<p class="bills-empty">' + t("billsEmpty") + "</p>") +
      '<p class="footnote">' + t("localOnlyFoot") + "</p>" +
      "</div>"
    );
  }

  function entryStatsHTML() {
    const month = defaultSnapshot();
    const year = defaultYearSnapshot();
    const primary = primaryInsightText(month);
    const primaryInsight = month.primaryInsight;
    const description = month.state === "empty"
      ? t("entryEmpty")
      : month.state === "single"
        ? t("entrySingle", { count: count(month.totals.allRecordCount) })
        : t("entryReady", { count: count(month.totals.includedRecordCount) });
    const preview = primary
      ? '<h2 class="entry-preview-title">' + primary.title + '</h2><p class="entry-preview-copy">' + primary.body + "</p>"
      : '<p class="entry-preview-copy">' + description + "</p>";
    const action = '<button type="button" class="btn-primary" data-action="open-home" data-kind="month" data-focus-key="entry-month">' + t("entryOpenMonth") + " " + icon("arrowRight", 18) + "</button>";
    return (
      '<div class="app-scroll entry-scroll">' +
      '<header class="entry-head"><h1 tabindex="-1" data-focus-heading>' + t("analyticsTitle") + "</h1>" +
      '<div class="entry-period-row"><span class="entry-period">' + formatPeriodTitle("month", month.key) + "</span>" + statusPill(month) + "</div></header>" +
      summaryStripHTML(month, true) +
      '<section class="entry-review entry-review-a" aria-labelledby="entry-review-title">' +
      '<div class="entry-review-top"><span class="eyebrow">' + t("reviewTag") + '</span><span class="entry-state-tag">' + t(month.state === "empty" ? "entryEmptyTag" : month.state === "single" ? "entrySingleTag" : "entryReadyTag") + "</span></div>" +
      '<h2 id="entry-review-title">' + t("reviewTitle") + "</h2>" + preview + action +
      '<div class="entry-year-link"><button type="button" class="entry-year-button" data-action="open-home" data-kind="year" data-focus-key="entry-year">' +
      '<span class="entry-year-title">' + t("entryYearTitle") + '</span><span class="entry-year-meta">' + t(year.state === "empty" ? "entryYearEmpty" : "entryYearReady", { period: formatPeriodTitle("year", year.key) }) + '</span><span class="entry-year-arrow" aria-hidden="true">' + icon("chevronRight", 18) + "</span></button></div>" +
      "</section>" +
      '<p class="footnote">' + t("localOnlyFoot") + "</p></div>"
    );
  }

  function meRowHTML(iconName, title, detail, key) {
    return (
      '<button type="button" class="me-row" data-action="prototype-only" data-focus-key="me-' + key + '">' +
      '<span class="me-row-icon" aria-hidden="true">' + icon(iconName, 20) + "</span>" +
      '<span class="me-row-copy"><span class="me-row-title">' + title + '</span><span class="me-row-detail">' + detail + "</span></span>" +
      '<span class="me-row-arrow" aria-hidden="true">' + icon("chevronRight", 18) + "</span></button>"
    );
  }

  function entryMeHTML() {
    const month = defaultSnapshot();
    let subtitle;
    if (month.state === "empty") subtitle = t("entryMeSubtitleEmpty");
    else if (month.state === "single") subtitle = t("entryMeSubtitleSingle");
    else subtitle = t("entryMeSubtitleReady", { period: formatPeriodTitle("month", month.key) });
    return (
      '<div class="app-scroll entry-scroll me-scroll">' +
      '<header class="entry-head me-head"><h1 tabindex="-1" data-focus-heading>' + t("meTitle") + "</h1></header>" +
      '<section class="me-section me-review-section" aria-labelledby="me-review-heading"><h2 id="me-review-heading" class="me-section-title">' + t("reviewTag") + "</h2>" +
      '<button type="button" class="me-review-row me-review-single" data-action="open-home" data-kind="month" data-focus-key="me-review">' +
      '<span class="me-review-icon" aria-hidden="true">' + icon("book", 21) + "</span>" +
      '<span class="me-row-copy"><span class="me-row-title">' + t("reviewTag") + '</span><span class="me-row-detail">' + subtitle + '</span><span class="me-row-helper">' + t("entryMeHelper") + "</span></span>" +
      '<span class="me-row-arrow" aria-hidden="true">' + icon("chevronRight", 19) + "</span></button></section>" +
      '<section class="me-section" aria-labelledby="me-section-bookkeeping"><h2 id="me-section-bookkeeping" class="me-section-title">' + t("meSectionBookkeeping") + "</h2>" +
      '<div class="me-group">' + meRowHTML("grid", t("meRowCategories"), t("meRowCategoriesDetail"), "categories") +
      meRowHTML("store", t("meRowMerchants"), t("meRowMerchantsDetail"), "merchants") +
      meRowHTML("tag", t("meRowTags"), t("meRowTagsDetail"), "tags") + "</div></section>" +
      '<section class="me-section" aria-labelledby="me-section-data"><h2 id="me-section-data" class="me-section-title">' + t("meSectionData") + "</h2>" +
      '<div class="me-group">' + meRowHTML("archive", t("meRowData"), t("meRowDataDetail"), "data") +
      meRowHTML("globe", t("meRowCurrency"), t("meRowCurrencyDetail"), "currency") +
      meRowHTML("sun", t("meRowAppearance"), t("meRowAppearanceDetail"), "appearance") + "</div></section>" +
      '<p class="footnote">' + t("localOnlyFoot") + "</p></div>"
    );
  }

  function tabbarHTML() {
    const active = state.screen === "entry-me" ? "me" : "charts";
    function item(key, iconName, label) {
      const isActive = key === active;
      const action = key === "charts" || key === "me" ? "tab-" + key : "prototype-tab";
      return '<button type="button" class="tab-item' + (isActive ? " is-active" : "") + '" data-action="' + action + '" data-focus-key="tab-' + key + '"' + (isActive ? ' aria-current="page"' : "") + ">" + icon(iconName, 22) + "<span>" + label + "</span></button>";
    }
    return '<nav class="tabbar" aria-label="' + t("tabbarLabel") + '">' +
      item("transactions", "list", t("tabTransactions")) +
      item("charts", "bars", t("tabCharts")) +
      item("add", "plus", t("tabAdd")) +
      item("me", "me", t("tabMe")) + "</nav>";
  }

  function shareDisplay(snapshot) {
    const payload = M.buildSharePayload(snapshot, state.share);
    const isMonth = snapshot.kind === "month";
    const display = {
      payload: payload,
      kicker: t(isMonth ? "shareCardKickerMonth" : "shareCardKickerYear"),
      period: formatPeriodTitle(snapshot.kind, snapshot.key),
      brand: payload.brand || "",
      hasContent: !!payload.hasContent,
      contentLines: [],
      messageTitle: t("shareNoContentTitle"),
      messageBody: t("shareNoContentBody"),
      footer: t("shareCardFooter")
    };
    if (!payload.hasContent) return display;
    if (payload.amounts) {
      const a = payload.amounts;
      display.contentLines.push({ kind: "amount", text: t("shareCardTotal", { amount: money(a.expenseMinor) }) });
      if (a.deltaMinor !== null && a.deltaMinor !== undefined) {
        if (a.deltaMinor === 0) display.contentLines.push({ kind: "change", text: t("shareCardVersusFlat") });
        else if (a.percent !== null && a.percent !== undefined) {
          const key = a.deltaMinor > 0 ? "shareVersusUpAmount" : "shareVersusDownAmount";
          display.contentLines.push({ kind: "change", text: t(key, { amount: money(Math.abs(a.deltaMinor)), percent: percent(a.percent, true) }) });
        } else {
          display.contentLines.push({ kind: "change", text: t(a.deltaMinor > 0 ? "shareVersusUpNoPercent" : "shareVersusDownNoPercent", { amount: money(Math.abs(a.deltaMinor)) }) });
        }
      }
    }
    if (payload.categories && payload.categories.length) {
      payload.categories.forEach(function (row) {
        let line;
        if (row.direction === "top") {
          line = t("shareCategoryTop", { category: catName(row.categoryId) });
        } else if (payload.amounts && row.deltaMinor !== undefined) {
          line = t(row.direction === "up" ? "shareCardCategoryMore" : "shareCardCategoryLess", {
            category: catName(row.categoryId), amount: money(Math.abs(row.deltaMinor))
          });
        } else {
          line = t(row.direction === "up" ? "shareCardCategoryUp" : "shareCardCategoryDown", { category: catName(row.categoryId) });
        }
        display.contentLines.push({ kind: "category", text: line });
      });
    }
    return display;
  }

  function shareCardHTML(snapshot) {
    const d = shareDisplay(snapshot);
    const brand = d.brand ? '<div class="share-card-brand">' + brandMark(20) + "<span>" + d.brand.toUpperCase() + "</span></div>" : "";
    let body = "";
    if (d.hasContent) {
      body = d.contentLines.map(function (line) {
        if (line.kind === "amount") return '<p class="share-card-amount">' + line.text + "</p>";
        if (line.kind === "change") return '<p class="share-card-change">' + line.text + "</p>";
        return '<p class="share-card-categories">' + line.text + "</p>";
      }).join("");
    } else {
      body = '<p class="share-empty-title">' + d.messageTitle + '</p><p class="share-empty-copy">' + d.messageBody + "</p>";
    }
    return (
      '<article class="share-card' + (d.hasContent ? " has-amounts" : " no-amounts") + '" data-has-content="' + (d.hasContent ? "true" : "false") + '" aria-labelledby="share-card-title">' +
      brand +
      '<div class="share-card-meta"><span>' + d.kicker + "</span><span>" + d.period + "</span></div>" +
      '<h2 class="share-card-title" id="share-card-title">' + d.period + "</h2>" +
      '<div class="share-card-rule" aria-hidden="true"></div>' +
      body +
      '<div class="share-card-footer"><span>' + d.footer + "</span><span aria-hidden=\"true\">↗</span></div>" +
      "</article>"
    );
  }

  function shareOptionRow(optionKey, label, checked) {
    return (
      '<label class="option-row">' +
      '<span class="option-copy">' + label + "</span>" +
      '<input class="switch-input" type="checkbox" data-change="share-option" data-option="' + optionKey + '" data-focus-key="share-' + optionKey + '"' + (checked ? " checked" : "") + ' aria-label="' + label + '">' +
      '<span class="switch-ui" aria-hidden="true"></span>' +
      "</label>"
    );
  }

  function shareScreenHTML(snapshot) {
    const topbar = '<header class="report-top"><button type="button" class="icon-button" data-action="back" data-focus-key="back" aria-label="' + t("back") + '">' + icon("chevronLeft", 23) + "</button></header>";
    const header = '<header class="share-head"><p class="eyebrow">' + t("shareTitle") + '</p><h1 tabindex="-1" data-focus-heading>' + t("shareResearchHeading") + "</h1>" +
      '<p class="share-subtitle">' + t("shareSubtitle") + "</p></header>";
    if (snapshot.state !== "ready") {
      return '<div class="app-scroll share-scroll">' + topbar + header +
        noticeHTML("info", t("shareP4Deferred"), t("shareP4DeferredBody")) +
        stateBlockHTML(snapshot) + "</div>";
    }
    const display = shareDisplay(snapshot);
    const disabled = display.hasContent ? "" : " disabled";
    return (
      '<div class="app-scroll share-scroll">' +
      topbar + header +
      noticeHTML("info", t("shareP4Deferred"), t("shareP4DeferredBody")) +
      '<section class="share-preview" aria-label="' + t("sharePreviewLabel") + '">' + shareCardHTML(snapshot) + "</section>" +
      '<section class="share-options" aria-labelledby="share-options-title">' +
      '<div class="section-heading"><h2 id="share-options-title">' + t("shareSettings") + "</h2></div>" +
      '<div class="option-list">' +
      shareOptionRow("includeAmounts", t("shareToggleAmounts"), state.share.includeAmounts) +
      shareOptionRow("includeCategories", t("shareToggleCategories"), state.share.includeCategories) +
      shareOptionRow("includeBrand", t("shareToggleBrand"), state.share.includeBrand) +
      "</div>" +
      '<p class="section-note">' + t("shareAtLeastOne") + "</p>" +
      '<p class="section-note share-reset-note">' + t("shareResetNote") + "</p>" +
      '<p class="section-note">' + t("sharePrivateNote") + "</p>" +
      "</section>" +
      '<div class="share-actions">' +
      '<button type="button" class="btn-primary" data-action="share-download" data-focus-key="share-download"' + disabled + ">" + icon("download", 18) + " " + t("shareSave") + "</button>" +
      '<button type="button" class="btn-secondary" data-action="share-system" data-focus-key="share-system"' + disabled + ">" + icon("share", 18) + " " + t("shareSystem") + "</button>" +
      "</div>" +
      (display.hasContent ? "" : '<p class="share-empty-note">' + t("shareDisabledBecauseEmpty") + "</p>") +
      '<p class="footnote">' + t("localOnlyFoot") + "</p>" +
      "</div>"
    );
  }

  function segmentText(text) {
    const segments = [];
    let latin = "";
    Array.from(String(text)).forEach(function (char) {
      if (/\s/.test(char)) {
        if (latin) { segments.push(latin); latin = ""; }
        segments.push(char);
      } else if (/[\u2E80-\u9FFF\uF900-\uFAFF]/.test(char)) {
        if (latin) { segments.push(latin); latin = ""; }
        segments.push(char);
      } else {
        latin += char;
      }
    });
    if (latin) segments.push(latin);
    return segments;
  }

  function wrapCanvasText(ctx, text, maxWidth) {
    const lines = [];
    let line = "";
    segmentText(text).forEach(function (segment) {
      if (/\s/.test(segment) && line === "") return;
      const candidate = line + segment;
      if (line !== "" && ctx.measureText(candidate).width > maxWidth) {
        lines.push(line.replace(/\s+$/, ""));
        line = /\s/.test(segment) ? "" : segment;
      } else {
        line = candidate;
      }
    });
    if (line.trim() !== "") lines.push(line.replace(/\s+$/, ""));
    return lines;
  }

  function drawCanvasLines(ctx, text, x, y, maxWidth, lineHeight, maxLines) {
    const lines = wrapCanvasText(ctx, text, maxWidth).slice(0, maxLines || 4);
    lines.forEach(function (line, index) { ctx.fillText(line, x, y + index * lineHeight); });
    return y + lines.length * lineHeight;
  }

  function makeShareCanvas() {
    const snapshot = currentSnapshot();
    const display = shareDisplay(snapshot);
    if (!display.hasContent) return null;
    const palette = state.theme === "dark"
      ? { bg: "#181D1A", fg: "#F2F0E7", muted: "#A5B0AA", accent: "#8DCEAB", rule: "#3A453E" }
      : { bg: "#FFFEFB", fg: "#17211E", muted: "#64716B", accent: "#1C564A", rule: "#DED8CA" };
    const canvas = document.createElement("canvas");
    canvas.width = 1080;
    canvas.height = 1350;
    const ctx = canvas.getContext("2d");
    const sans = "'SF Pro Display', 'PingFang SC', 'Noto Sans CJK SC', 'Helvetica Neue', sans-serif";
    ctx.fillStyle = palette.bg;
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.textBaseline = "top";
    ctx.fillStyle = palette.rule;
    ctx.fillRect(88, 86, 904, 2);
    let y = 128;
    if (display.brand) {
      ctx.fillStyle = palette.accent;
      ctx.fillRect(88, y, 34, 34);
      ctx.fillStyle = palette.bg;
      ctx.fillRect(97, y + 8, 16, 2);
      ctx.fillRect(97, y + 14, 16, 2);
      ctx.fillRect(97, y + 20, 9, 2);
      ctx.fillStyle = palette.fg;
      ctx.font = "600 22px " + sans;
      ctx.fillText(display.brand.toUpperCase(), 138, y + 5);
      y += 70;
    }
    ctx.fillStyle = palette.muted;
    ctx.font = "600 22px " + sans;
    ctx.fillText(display.kicker, 88, y);
    ctx.textAlign = "right";
    ctx.fillText(display.period, 992, y);
    ctx.textAlign = "left";
    y += 70;
    ctx.fillStyle = palette.fg;
    ctx.font = "700 86px " + sans;
    y = drawCanvasLines(ctx, display.period, 84, y, 920, 102, 2);
    y += 42;
    ctx.fillStyle = palette.rule;
    ctx.fillRect(88, y, 904, 2);
    y += 58;
    display.contentLines.forEach(function (line) {
      if (line.kind === "amount") {
        ctx.fillStyle = palette.fg;
        ctx.font = "650 54px " + sans;
        y = drawCanvasLines(ctx, line.text, 88, y, 900, 70, 2);
        y += 14;
      } else if (line.kind === "change") {
        ctx.fillStyle = palette.muted;
        ctx.font = "500 32px " + sans;
        y = drawCanvasLines(ctx, line.text, 88, y, 900, 46, 2);
        y += 12;
      } else {
        ctx.fillStyle = palette.accent;
        ctx.font = "600 32px " + sans;
        y = drawCanvasLines(ctx, line.text, 88, y, 900, 46, 2);
        y += 10;
      }
    });
    ctx.fillStyle = palette.muted;
    ctx.font = "400 24px " + sans;
    ctx.fillText(display.footer, 88, 1260);
    ctx.fillStyle = palette.rule;
    ctx.fillRect(88, 1224, 904, 2);
    window.P4_APP.lastShareExport = {
      filename: "personal-ledger-review-" + snapshot.key + ".png",
      width: 1080,
      height: 1350,
      period: display.period,
      kicker: display.kicker,
      brand: display.brand,
      payload: JSON.parse(JSON.stringify(display.payload)),
      contentLines: display.contentLines.map(function (line) { return { kind: line.kind, text: line.text }; })
    };
    return {
      canvas: canvas,
      snapshot: snapshot,
      display: display,
      filename: "personal-ledger-review-" + snapshot.key + ".png"
    };
  }

  function canvasBlob(canvas) {
    return new Promise(function (resolve, reject) {
      canvas.toBlob(function (blob) {
        if (blob) resolve(blob);
        else reject(new Error("canvas-to-blob-failed"));
      }, "image/png");
    });
  }

  async function downloadShareImage() {
    try {
      const made = makeShareCanvas();
      if (!made) { showToast(t("shareDisabledBecauseEmpty")); return; }
      const blob = await canvasBlob(made.canvas);
      const url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = made.filename;
      document.body.appendChild(link);
      link.click();
      link.remove();
      window.setTimeout(function () { URL.revokeObjectURL(url); }, 1200);
      showToast(t("shareDownloaded"));
    } catch (error) {
      showToast(t("prototypeOnly"));
    }
  }

  async function systemShareImage() {
    try {
      const made = makeShareCanvas();
      if (!made) { showToast(t("shareDisabledBecauseEmpty")); return; }
      const blob = await canvasBlob(made.canvas);
      const file = new File([blob], made.filename, { type: "image/png" });
      if (navigator.canShare && navigator.canShare({ files: [file] }) && navigator.share) {
        await navigator.share({ files: [file], title: t("shareTitle") });
      } else {
        showToast(t("shareSystemUnavailable"));
      }
    } catch (error) {
      if (error && error.name === "AbortError") return;
      showToast(t("shareSystemUnavailable"));
    }
  }

  function screenHTML(snapshot) {
    if (state.screen === "entry-stats") return entryStatsHTML();
    if (state.screen === "entry-me") return entryMeHTML();
    if (state.screen === "bills") return billsScreenHTML(snapshot);
    if (state.screen === "share") return shareScreenHTML(snapshot);
    return homeScreenHTML(snapshot);
  }

  function commit(options) {
    const opts = options || {};
    const previousScroller = qs(".app-scroll", els.appRoot);
    const previousScroll = previousScroller ? previousScroller.scrollTop : 0;
    const active = document.activeElement;
    const activeInPhone = !!(active && els.phoneScreen && els.phoneScreen.contains(active));
    const activeKey = activeInPhone && active.getAttribute ? active.getAttribute("data-focus-key") : null;
    const snapshot = currentSnapshot();

    if (state.screen === "bills" && !state.billContext) state.screen = "home";
    applyStateToDocument(snapshot);
    els.appRoot.innerHTML = screenHTML(snapshot);
    els.tabRoot.innerHTML = state.screen === "entry-stats" || state.screen === "entry-me" ? tabbarHTML() : "";
    if (els.sheetRoot) els.sheetRoot.innerHTML = "";

    const scroller = qs(".app-scroll", els.appRoot);
    if (scroller) {
      const targetScroll = opts.scrollTop !== undefined ? opts.scrollTop : opts.preserveScroll ? previousScroll : 0;
      // Restored report position must be immediate, not a smooth animation
      // from the top of the page. The stylesheet's smooth scrolling is for
      // user-initiated movement only.
      try { scroller.scrollTo({ top: targetScroll, left: 0, behavior: "instant" }); }
      catch (error) { scroller.scrollTop = targetScroll; }
    }

    let target = null;
    if (opts.focusHeading) target = qs("[data-focus-heading]", els.appRoot);
    else {
      const wantedKey = opts.focusKey !== undefined ? opts.focusKey : activeKey;
      if (wantedKey) target = qs('[data-focus-key="' + wantedKey + '"]', els.appRoot) || qs('[data-focus-key="' + wantedKey + '"]', els.tabRoot);
    }
    if (target && typeof target.focus === "function") target.focus({ preventScroll: true });
    updateLab();
    updateURL();
  }

  function openHomeFromEntry(kind) {
    const from = state.screen;
    if (from === "entry-stats" || from === "entry-me") {
      state.entryOrigin = from;
      const defaults = M.getDefaultSelection(state.scenario);
      if (kind === "month") state.monthKey = defaults.month;
      else state.year = defaults.year;
    }
    state.kind = kind === "year" ? "year" : "month";
    state.screen = "home";
    state.evidenceOpen = { main: false, streak: false };
    state.billContext = null;
    commit({ focusHeading: true });
  }

  function openShare() {
    state.share = {
      includeAmounts: false,
      includeCategories: false,
      includeBrand: false
    };
    state.shareReturn = state.screen === "entry-stats" || state.screen === "entry-me" ? "home" : state.screen;
    state.screen = "share";
    commit({ focusHeading: true });
  }

  function openBills(categoryId, source, key, triggerKey) {
    const snapshot = currentSnapshot();
    const context = source === "streak"
      ? makeStreakBillContext(snapshot, categoryId, key)
      : makeMainBillContext(snapshot, categoryId);
    if (!context) return;
    const scroller = qs(".app-scroll", els.appRoot);
    state.returnScroll = scroller ? scroller.scrollTop : 0;
    state.returnFocusKey = triggerKey || null;
    state.billReturnScreen = state.screen;
    state.billContext = context;
    state.billSelectedKey = source === "streak"
      ? (key && context.keys.indexOf(key) !== -1 ? key : context.keys[context.keys.length - 1])
      : context.keys[0];
    state.screen = "bills";
    commit({ focusHeading: true });
  }

  function leaveBills() {
    const trigger = state.returnFocusKey;
    const top = state.returnScroll;
    state.screen = state.billReturnScreen || "home";
    state.billContext = null;
    state.billSelectedKey = null;
    commit({ scrollTop: top, focusKey: trigger || undefined });
  }

  function leaveShare() {
    state.share = {
      includeAmounts: false,
      includeCategories: false,
      includeBrand: false
    };
    state.screen = "home";
    commit({ focusHeading: true });
  }

  function goBack() {
    if (state.screen === "bills") { leaveBills(); return; }
    if (state.screen === "share") { leaveShare(); return; }
    if (state.screen === "home") {
      state.screen = state.entryOrigin === "entry-me" ? "entry-me" : "entry-stats";
      state.billContext = null;
      commit({ focusHeading: true });
    }
  }

  function stepPeriod(direction) {
    const snapshot = currentSnapshot();
    if (direction < 0 && !canGoPrevious(snapshot.kind, snapshot.key)) return;
    if (direction > 0 && !canGoNext(snapshot.kind, snapshot.key)) return;
    const target = direction < 0 ? previousKeyFor(snapshot.kind, snapshot.key) : nextKeyFor(snapshot.kind, snapshot.key);
    if (snapshot.kind === "month") state.monthKey = target;
    else state.year = Number(target);
    state.evidenceOpen = { main: false, streak: false };
    commit({ focusKey: direction < 0 ? "prev" : "next" });
  }

  function applyScenario(scenario) {
    state.scenario = oneOf(scenario, M.SCENARIOS, "complete");
    const defaults = M.getDefaultSelection(state.scenario);
    state.monthKey = defaults.month;
    state.year = defaults.year;
    state.evidenceOpen = { main: false, streak: false };
    state.billContext = null;
    state.billSelectedKey = null;
    if (state.screen === "bills") state.screen = "home";
    commit();
  }

  function applyPreset(name) {
    const base = function () {
      state.scenario = "complete";
      state.monthKey = "2026-11";
      state.year = 2025;
      state.kind = "month";
      state.screen = "home";
      state.hideAmounts = false;
      state.evidenceOpen = { main: false, streak: false };
      state.billContext = null;
      state.billSelectedKey = null;
      state.entryOrigin = "entry-stats";
      state.textSize = "normal";
      state.theme = "light";
    };
    if (name === "entry-stats") {
      base(); state.screen = "entry-stats"; state.entryOrigin = "entry-stats";
    } else if (name === "entry-me") {
      base(); state.screen = "entry-me"; state.entryOrigin = "entry-me";
    } else if (name === "home" || name === "evidence") {
      base(); state.screen = "home"; state.evidenceOpen.main = name === "evidence";
    } else if (name === "bills-main") {
      base(); state.evidenceOpen.main = true; openBills("shopping", "main", null, "bill-main-shopping");
      return;
    } else if (name === "bills-main-prev") {
      base(); openBills("shopping", "main", null, "bill-main-shopping");
      state.billSelectedKey = state.billContext.keys[1];
      commit({ preserveScroll: true });
      return;
    } else if (name === "bills-streak") {
      base(); state.evidenceOpen.streak = true; openBills("transport", "streak", "2026-08", "bill-streak-2026-08");
      return;
    } else if (name === "hidden") {
      base(); state.screen = "home"; state.hideAmounts = true;
    } else if (name === "incomplete") {
      base(); state.screen = "home"; state.monthKey = "2026-12";
    } else if (name === "insufficient") {
      base(); state.scenario = "sparse"; state.monthKey = M.getDefaultSelection("sparse").month; state.screen = "home";
    } else if (name === "empty") {
      base(); state.scenario = "empty"; state.screen = "home";
    } else if (name === "unconverted") {
      base(); state.scenario = "unconverted"; state.screen = "home";
    } else if (name === "unconverted-hidden") {
      base(); state.scenario = "unconverted"; state.screen = "home"; state.hideAmounts = true;
    } else if (name === "share-default") {
      base(); state.screen = "share";
      state.share = { includeAmounts: false, includeCategories: false, includeBrand: false };
    } else if (name === "share-amount") {
      base(); state.screen = "share";
      state.share = { includeAmounts: true, includeCategories: false, includeBrand: false };
    } else if (name === "year") {
      base(); state.kind = "year"; state.year = 2025; state.screen = "home";
    } else if (name === "english-large") {
      base(); state.lang = "en"; state.textSize = "large"; state.screen = "home";
    } else if (name === "dark") {
      base(); state.theme = "dark"; state.screen = "home";
    } else {
      return;
    }
    commit({ focusHeading: true });
  }

  function handleAction(actionEl) {
    const action = actionEl.getAttribute("data-action");
    switch (action) {
      case "prototype-only":
        showToast(t("prototypeOnly"));
        break;
      case "prototype-tab":
        showToast(t("tabPrototype"));
        break;
      case "tab-charts":
        state.screen = "entry-stats"; state.entryOrigin = "entry-stats"; commit({ focusHeading: true });
        break;
      case "tab-me":
        state.screen = "entry-me"; state.entryOrigin = "entry-me"; commit({ focusHeading: true });
        break;
      case "back":
        goBack();
        break;
      case "toggle-amounts":
        state.hideAmounts = !state.hideAmounts;
        commit({ preserveScroll: true, focusKey: "toggle-amounts" });
        break;
      case "open-home":
        openHomeFromEntry(actionEl.dataset.kind || "month");
        break;
      case "open-share":
        openShare();
        break;
      case "open-bills":
        openBills(actionEl.dataset.category, actionEl.dataset.source || "main", actionEl.dataset.billKey || null, actionEl.getAttribute("data-focus-key"));
        break;
      case "toggle-evidence":
        if (actionEl.dataset.evidence === "streak") state.evidenceOpen.streak = !state.evidenceOpen.streak;
        else state.evidenceOpen.main = !state.evidenceOpen.main;
        commit({ preserveScroll: true, focusKey: evidenceToggleKey(actionEl.dataset.evidence === "streak" ? "streak" : "main") });
        break;
      case "prev":
        stepPeriod(-1);
        break;
      case "next":
        stepPeriod(1);
        break;
      case "share-download":
        downloadShareImage();
        break;
      case "share-system":
        systemShareImage();
        break;
      default:
        break;
    }
  }

  function onDocumentClick(event) {
    const labButton = event.target.closest("[data-lab]");
    if (labButton) {
      if (labButton.dataset.lab === "theme") state.theme = oneOf(labButton.dataset.value, VALID_THEMES, "light");
      if (labButton.dataset.lab === "text") state.textSize = oneOf(labButton.dataset.value, VALID_TEXT, "normal");
      commit();
      return;
    }
    if (event.target.closest("#labLongPreset")) {
      applyPreset("english-large");
      return;
    }
    const presetButton = event.target.closest("[data-preset]");
    if (presetButton) {
      applyPreset(presetButton.dataset.preset);
      return;
    }
    const actionEl = event.target.closest("[data-action]");
    if (!actionEl || actionEl.disabled) return;
    handleAction(actionEl);
  }

  function onDocumentChange(event) {
    const target = event.target;
    if (target === els.labScenario) { applyScenario(target.value); return; }
    if (target === els.labLanguage) {
      state.lang = oneOf(target.value, VALID_LANGS, "zh-Hans");
      commit();
      return;
    }
    const change = target.getAttribute("data-change");
    if (change === "kind") {
      state.kind = oneOf(target.value, VALID_KINDS, "month");
      state.evidenceOpen = { main: false, streak: false };
      commit({ focusKey: target.getAttribute("data-focus-key") });
    } else if (change === "bill-period") {
      state.billSelectedKey = target.value;
      commit({ focusKey: target.getAttribute("data-focus-key"), scrollTop: 0 });
    } else if (change === "share-option") {
      state.share[target.dataset.option] = !!target.checked;
      commit({ preserveScroll: true, focusKey: target.getAttribute("data-focus-key") });
    }
  }

  function bindEvents() {
    document.addEventListener("click", onDocumentClick);
    document.addEventListener("change", onDocumentChange);
  }
})();
