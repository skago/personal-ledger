/*
 * Personal Ledger P4.0 — standalone interaction prototype.
 *
 * Runs from file://. No network requests, no third-party libraries, no real
 * ledger data. All figures come from window.P4Model.
 */
(function () {
  "use strict";

  const M = window.P4Model;
  const I = window.P4I18n;

  const VALID_DIRECTIONS = ["a", "b"];
  const VALID_LANGS = ["zh-Hans", "zh-Hant", "en"];
  const VALID_SCENARIOS = ["complete", "unconverted", "sparse", "empty"];
  const VALID_SCREENS = ["entry-stats", "entry-me", "home", "detail", "share"];
  const VALID_THEMES = ["light", "dark"];
  const VALID_TEXT = ["normal", "large"];
  const VALID_KINDS = ["month", "year"];
  const VALID_SHARE_THEMES = ["paper", "pine", "ink"];
  const VALID_DETAIL_TABS = ["changes", "places", "rhythm"];

  const state = {
    direction: "a",
    scenario: "complete",
    lang: "zh-Hans",
    theme: "light",
    textSize: "normal",
    screen: "entry-stats",
    entryOrigin: "entry-stats",
    kind: "month",
    monthKey: "2026-11",
    year: 2025,
    hideAmounts: false,
    detailTab: "changes",
    sheet: null,
    returnFocusKey: null,
    shareReturn: "home",
    share: {
      includeAmounts: false,
      includeCategories: true,
      includeBrand: false,
      theme: "paper"
    }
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
    check: '<path d="m5 12.5 4.5 4.5L19 7"/>',
    lock: '<rect x="5" y="10" width="14" height="10" rx="2.5"/><path d="M8 10V7.5a4 4 0 0 1 8 0V10"/>',
    close: '<path d="M6 6l12 12M18 6 6 18"/>'
  };

  function qs(selector, root) {
    return (root || document).querySelector(selector);
  }

  function qsa(selector, root) {
    return Array.from((root || document).querySelectorAll(selector));
  }

  function icon(name, size) {
    const body = ICON_BODIES[name] || ICON_BODIES.info;
    const dim = size || 20;
    return '<svg class="icon" width="' + dim + '" height="' + dim + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">' + body + "</svg>";
  }

  function brandMark(size) {
    const dim = size || 22;
    return '<svg class="small-mark" width="' + dim + '" height="' + dim + '" viewBox="0 0 36 36" aria-hidden="true" focusable="false"><rect x="2" y="2" width="32" height="32" rx="10" fill="currentColor"></rect><path d="M11 11.5h14M11 18h14M11 24.5h8" fill="none" stroke="var(--brand-ink, #fff)" stroke-width="2.2" stroke-linecap="round"></path><circle cx="25.2" cy="24.5" r="2.2" fill="var(--brand-ink, #fff)"></circle></svg>';
  }

  function t(key, vars) {
    return I.t(state.lang, key, vars);
  }

  function catName(id) {
    return I.categoryName(state.lang, id);
  }

  function merchantName(id) {
    return I.merchantName(state.lang, id);
  }

  function locale() {
    return I.LOCALE_TAGS[state.lang] || "en-US";
  }

  function fmtCount(number) {
    return new Intl.NumberFormat(locale()).format(number);
  }

  const CURRENCY_DIGITS = { JPY: 0, KRW: 0 };
  const MASK = "••••";

  function fmtMoney(minor, currencyCode) {
    const code = currencyCode || M.BASE_CURRENCY;
    const digits = Object.prototype.hasOwnProperty.call(CURRENCY_DIGITS, code) ? CURRENCY_DIGITS[code] : 2;
    const major = minor / Math.pow(10, digits);
    const formatter = new Intl.NumberFormat(locale(), {
      style: "currency",
      currency: code,
      currencyDisplay: "narrowSymbol",
      minimumFractionDigits: digits,
      maximumFractionDigits: digits
    });
    const sign = major < 0 ? "−" : "";
    return sign + formatter.format(Math.abs(major));
  }

  function fmtExpenseSigned(minor) {
    return minor > 0 ? "−" + fmtMoney(minor) : fmtMoney(minor);
  }

  function displayMoney(minor, hidden, currencyCode) {
    return hidden ? MASK : fmtMoney(minor, currencyCode);
  }

  function displayDelta(minor, hidden, currencyCode) {
    if (hidden) return MASK;
    if (minor > 0) return "+" + fmtMoney(minor, currencyCode);
    if (minor < 0) return "−" + fmtMoney(Math.abs(minor), currencyCode);
    return fmtMoney(0, currencyCode);
  }

  function fmtPercent(value, signed) {
    if (value === null || value === undefined) return "";
    let text = Math.abs(value).toFixed(1) + "%";
    if (signed) {
      if (value > 0) text = "+" + text;
      if (value < 0) text = "−" + text;
    } else if (value < 0) {
      text = "−" + text;
    }
    return text;
  }

  function pctOrMask(value, hidden, signed) {
    if (hidden) return MASK;
    return fmtPercent(value, signed);
  }

  function hiddenMoneyIf(hidden, minor, currencyCode) {
    return hidden ? MASK : fmtMoney(minor, currencyCode);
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

  function formatMonthDay(ds) {
    return fmtDate(ds, { month: "short", day: "numeric" });
  }

  function formatFullDate(ds, includeYear) {
    const options = { month: "short", day: "numeric" };
    if (includeYear !== false) options.year = "numeric";
    return fmtDate(ds, options);
  }

  function formatDateRange(start, end) {
    return formatMonthDay(start) + " – " + formatMonthDay(end);
  }

  function selectedKey() {
    return state.kind === "month" ? state.monthKey : String(state.year);
  }

  function snapshotFor(kind, key) {
    return M.snapshot(state.scenario, kind, key);
  }

  function currentSnapshot() {
    return snapshotFor(state.kind, selectedKey());
  }

  function defaultSnapshots() {
    const defaults = M.getDefaultSelection(state.scenario);
    return {
      month: snapshotFor("month", defaults.month),
      year: snapshotFor("year", String(defaults.year))
    };
  }

  function isValidMonthKey(value) {
    if (typeof value !== "string" || !/^\d{4}-\d{2}$/.test(value)) return false;
    const p = M.parseMonthKey(value);
    if (!(p.month >= 1 && p.month <= 12)) return false;
    return value >= M.PERIOD_MIN_MONTH && value <= M.PERIOD_MAX_MONTH;
  }

  function validYear(value) {
    const n = Number(value);
    return Number.isInteger(n) && n >= M.PERIOD_MIN_YEAR && n <= M.PERIOD_MAX_YEAR;
  }

  function oneOf(value, allowed, fallback) {
    return allowed.indexOf(value) !== -1 ? value : fallback;
  }

  function readQueryState() {
    const p = new URLSearchParams(window.location.search);
    const scenario = oneOf(p.get("scenario"), VALID_SCENARIOS, "complete");
    const defaults = M.getDefaultSelection(scenario);
    const kind = oneOf(p.get("kind"), VALID_KINDS, "month");
    const monthValue = isValidMonthKey(p.get("month")) ? p.get("month") : defaults.month;
    const yearValue = validYear(p.get("year")) ? Number(p.get("year")) : defaults.year;
    let screen = oneOf(p.get("screen"), VALID_SCREENS, "entry-stats");
    let entryOrigin = oneOf(p.get("entryOrigin"), ["entry-stats", "entry-me"], screen === "entry-me" ? "entry-me" : "entry-stats");
    if (screen === "entry-me") entryOrigin = "entry-me";
    const shareReturn = oneOf(p.get("shareReturn"), ["home", "detail"], "home");
    return {
      direction: oneOf(p.get("direction"), VALID_DIRECTIONS, "a"),
      scenario: scenario,
      lang: oneOf(p.get("lang"), VALID_LANGS, "zh-Hans"),
      theme: oneOf(p.get("theme"), VALID_THEMES, "light"),
      textSize: oneOf(p.get("text"), VALID_TEXT, "normal"),
      screen: screen,
      entryOrigin: entryOrigin,
      kind: kind,
      monthKey: monthValue,
      year: yearValue,
      hideAmounts: p.get("hidden") === "1",
      detailTab: oneOf(p.get("detailTab"), VALID_DETAIL_TABS, "changes"),
      sheet: null,
      returnFocusKey: null,
      shareReturn: shareReturn,
      share: {
        includeAmounts: p.get("shareAmounts") === "1",
        includeCategories: p.get("shareCategories") !== "0",
        includeBrand: p.get("shareBrand") === "1",
        theme: oneOf(p.get("shareTheme"), VALID_SHARE_THEMES, "paper")
      }
    };
  }

  function applyStateToDocument(snapshot) {
    document.documentElement.lang = state.lang;
    document.documentElement.dataset.theme = state.theme;
    document.documentElement.dataset.text = state.textSize;
    if (els.phoneScreen) {
      els.phoneScreen.dataset.theme = state.theme;
      els.phoneScreen.dataset.direction = state.direction;
      const showTabs = state.screen === "entry-stats" || state.screen === "entry-me";
      els.phoneScreen.dataset.tabs = showTabs ? "true" : "false";
    }
    if (els.appRoot) {
      els.appRoot.className = "app-root dir-" + state.direction + (state.textSize === "large" ? " text-large" : "");
    }
    const title = screenDocumentTitle(snapshot);
    document.title = "Personal Ledger · " + title;
  }

  function screenDocumentTitle(snapshot) {
    if (state.screen === "entry-stats") return t("analyticsTitle");
    if (state.screen === "entry-me") return t("meTitle");
    if (state.screen === "share") return t("shareTitle");
    return formatPeriodTitle(snapshot.kind, snapshot.key) + " · " + t(snapshot.kind === "month" ? "kickerMonth" : "kickerYear");
  }

  function updateURL() {
    const q = new URLSearchParams();
    q.set("direction", state.direction);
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
    if (state.detailTab !== "changes") q.set("detailTab", state.detailTab);
    if (state.screen === "share") {
      q.set("shareReturn", state.shareReturn);
      q.set("shareAmounts", state.share.includeAmounts ? "1" : "0");
      q.set("shareCategories", state.share.includeCategories ? "1" : "0");
      q.set("shareBrand", state.share.includeBrand ? "1" : "0");
      q.set("shareTheme", state.share.theme);
    }
    try {
      window.history.replaceState(null, "", window.location.pathname + "?" + q.toString());
    } catch (error) {
      // file:// browsers can restrict history modifications; deep links from the
      // query still work when the page is opened with those parameters.
    }
  }

  function labScenarioLabel(scenario) {
    return {
      complete: "完整数据 · 2024–2026",
      unconverted: "完整数据 + 未换算",
      sparse: "数据不足 · 只有一笔",
      empty: "无账单"
    }[scenario] || scenario;
  }

  function updateLab() {
    const snapshot = state.screen === "entry-stats" || state.screen === "entry-me" ? null : currentSnapshot();
    qsa("[data-lab]").forEach(function (button) {
      const key = button.dataset.lab;
      let active = false;
      if (key === "direction") active = button.dataset.value === state.direction;
      if (key === "theme") active = button.dataset.value === state.theme;
      if (key === "text") active = button.dataset.value === state.textSize;
      button.setAttribute("aria-pressed", active ? "true" : "false");
      button.classList.toggle("is-active", active);
    });
    if (els.labScenario) els.labScenario.value = state.scenario;
    if (els.labLanguage) els.labLanguage.value = state.lang;
    if (els.labReadDirection) els.labReadDirection.textContent = "方案 " + state.direction.toUpperCase();
    if (els.labReadPeriod) els.labReadPeriod.textContent = formatPeriodTitle(state.kind, selectedKey());
    if (els.labReadScenario) els.labReadScenario.textContent = labScenarioLabel(state.scenario);
    if (els.labReadState) {
      if (state.screen === "entry-stats") els.labReadState.textContent = "统计页入口";
      else if (state.screen === "entry-me") els.labReadState.textContent = "我的页入口";
      else if (state.screen === "home") els.labReadState.textContent = "首页 · " + snapshot.state;
      else if (state.screen === "detail") els.labReadState.textContent = "详情 · " + snapshot.state;
      else els.labReadState.textContent = "分享预览";
    }
  }

  function showToast(text) {
    if (!els.toast) return;
    els.toast.textContent = text;
    els.toast.classList.add("is-visible");
    window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(function () {
      els.toast.classList.remove("is-visible");
    }, 2800);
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
    els.labReadDirection = document.getElementById("labReadDirection");
    els.labReadPeriod = document.getElementById("labReadPeriod");
    els.labReadScenario = document.getElementById("labReadScenario");
    els.labReadState = document.getElementById("labReadState");
    Object.assign(state, readQueryState());
    bindEvents();
    commit({ focusHeading: false });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }

  // Exposed for local QA only. This is not used by the product design.
  window.P4_APP = {
    getState: function () { return JSON.parse(JSON.stringify(state)); },
    snapshot: function () { return currentSnapshot(); },
    commit: commit
  };

  function allocateShares(rows) {
    const out = {};
    if (!rows || !rows.length) return out;
    const total = rows.reduce(function (sum, row) { return sum + row.amountMinor; }, 0);
    if (total <= 0) return out;
    const exact = rows.map(function (row) { return (row.amountMinor * 1000) / total; });
    const base = exact.map(function (value) { return Math.floor(value); });
    let remainder = 1000 - base.reduce(function (sum, value) { return sum + value; }, 0);
    const order = rows.map(function (row, index) {
      return { index: index, fraction: exact[index] - base[index], amount: row.amountMinor };
    }).sort(function (a, b) {
      if (b.fraction !== a.fraction) return b.fraction - a.fraction;
      return b.amount - a.amount;
    });
    let cursor = 0;
    while (remainder > 0 && order.length > 0) {
      base[order[cursor % order.length].index] += 1;
      cursor += 1;
      remainder -= 1;
    }
    rows.forEach(function (row, index) { out[row.id] = base[index]; });
    return out;
  }

  function shareTenths(snapshot, categoryId) {
    const shares = allocateShares(snapshot.categories);
    return shares[categoryId] === undefined ? 0 : shares[categoryId];
  }

  function formatShareTenths(tenths) {
    return (tenths / 10).toFixed(1) + "%";
  }

  function comparisonText(snapshot, hidden) {
    const c = snapshot.comparison;
    if (!c) return "";
    const textKey = snapshot.kind === "month"
      ? (c.expenseDeltaMinor > 0 ? "compareUpMonth" : c.expenseDeltaMinor < 0 ? "compareDownMonth" : "compareFlatMonth")
      : (c.expenseDeltaMinor > 0 ? "compareUpYear" : c.expenseDeltaMinor < 0 ? "compareDownYear" : "compareFlatYear");
    if (c.expenseDeltaMinor === 0) {
      return '<p class="comparison comparison-flat">' + t(textKey) + "</p>";
    }
    const directionClass = c.expenseDeltaMinor > 0 ? "comparison-up" : "comparison-down";
    let text = t(textKey, { amount: displayMoney(Math.abs(c.expenseDeltaMinor), hidden) });
    if (c.hasComparableExpense && c.expensePercent !== null) {
      text += " · " + pctOrMask(c.expensePercent, hidden, true);
    }
    const symbol = c.expenseDeltaMinor > 0 ? "↑" : "↓";
    return '<p class="comparison ' + directionClass + '"><span aria-hidden="true">' + symbol + "</span> " + text + "</p>";
  }

  function statusPill(snapshot) {
    const text = snapshot.isComplete
      ? t("statusComplete")
      : t("statusThrough", { date: formatMonthDay(snapshot.asOf) });
    return '<span class="status-pill' + (snapshot.isComplete ? "" : " status-pill-open") + '">' + text + "</span>";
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

  function kindSwitchHTML() {
    return (
      '<fieldset class="segmented kind-switch">' +
      '<legend class="visually-hidden">' + t("periodMonth") + " / " + t("periodYear") + "</legend>" +
      '<label class="seg-option"><input type="radio" name="review-kind" value="month" data-change="kind" data-focus-key="kind-month"' + (state.kind === "month" ? " checked" : "") + '><span>' + t("periodMonth") + "</span></label>" +
      '<label class="seg-option"><input type="radio" name="review-kind" value="year" data-change="kind" data-focus-key="kind-year"' + (state.kind === "year" ? " checked" : "") + '><span>' + t("periodYear") + "</span></label>" +
      "</fieldset>"
    );
  }

  function reportTopbar(snapshot) {
    const shareButton = snapshot.state === "ready"
      ? '<button type="button" class="icon-button" data-action="open-share" data-focus-key="open-share" aria-label="' + t("share") + '">' + icon("share", 21) + "</button>"
      : "";
    return (
      '<header class="report-top">' +
      '<button type="button" class="icon-button" data-action="back" data-focus-key="back" aria-label="' + t("back") + '">' + icon("chevronLeft", 23) + "</button>" +
      '<div class="top-actions">' +
      '<button type="button" class="icon-button' + (state.hideAmounts ? " is-pressed" : "") + '" data-action="toggle-amounts" data-focus-key="toggle-amounts" aria-pressed="' + (state.hideAmounts ? "true" : "false") + '" aria-label="' + t(state.hideAmounts ? "showAmounts" : "hideAmounts") + '">' + icon(state.hideAmounts ? "eyeOff" : "eye", 21) + "</button>" +
      shareButton +
      "</div>" +
      "</header>"
    );
  }

  function reportHeaderHTML(snapshot, detail) {
    const kind = snapshot.kind;
    const key = snapshot.key;
    const hasPrev = canGoPrevious(kind, key);
    const hasNext = canGoNext(kind, key);
    const prevKey = previousKeyFor(kind, key);
    const nextKey = nextKeyFor(kind, key);
    const prevLabel = hasPrev ? t("previousNamed", { period: formatPeriodTitle(kind, prevKey) }) : t("noEarlier");
    const nextLabel = hasNext ? t("nextNamed", { period: formatPeriodTitle(kind, nextKey) }) : t("noLater");
    const kicker = detail
      ? t(kind === "month" ? "kickerMonthDetail" : "kickerYearDetail")
      : t(kind === "month" ? "kickerMonth" : "kickerYear");
    const coverNote = state.direction === "b" && !detail
      ? '<p class="b-cover-note">' + t("bCoverNote") + "</p>"
      : "";
    return (
      '<header class="report-head' + (detail ? " is-detail" : "") + (state.direction === "b" && !detail ? " b-cover-head" : "") + '">' +
      '<p class="eyebrow">' + kicker + "</p>" +
      '<div class="period-nav-row">' +
      '<button type="button" class="period-arrow" data-action="prev" data-focus-key="prev" ' + (hasPrev ? "" : "disabled") + ' aria-label="' + prevLabel + '">' + icon("chevronLeft", 22) + "</button>" +
      '<h1 class="period-title" tabindex="-1" data-focus-heading>' + formatPeriodTitle(kind, key) + "</h1>" +
      '<button type="button" class="period-arrow" data-action="next" data-focus-key="next" ' + (hasNext ? "" : "disabled") + ' aria-label="' + nextLabel + '">' + icon("chevronRight", 22) + "</button>" +
      "</div>" +
      coverNote +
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
      html += noticeHTML(
        "warn",
        t(snapshot.kind === "month" ? "incompleteMonthTitle" : "incompleteYearTitle", { date: formatMonthDay(snapshot.asOf) }),
        t(snapshot.kind === "month" ? "incompleteMonthBody" : "incompleteYearBody")
      );
    } else if (snapshot.comparisonReason === "previousNoRecords") {
      html += noticeHTML("info", t("previousLabel"), t("noPrevious"));
    } else if (snapshot.comparisonReason === "insufficientHistory") {
      html += noticeHTML("info", t("previousLabel"), t("insufficientHistory", { date: formatFullDate(snapshot.ledgerEarliest) }));
    }
    if (state.hideAmounts) {
      html += '<p class="privacy-banner">' + icon("eyeOff", 16) + "<span>" + t("amountsHiddenBanner") + "</span></p>";
    }
    return html;
  }

  function comparisonForInsightText(delta, hidden) {
    if (delta > 0) return t("insightChangeTotalUp", { amount: displayMoney(Math.abs(delta), hidden) });
    if (delta < 0) return t("insightChangeTotalDown", { amount: displayMoney(Math.abs(delta), hidden) });
    return t("insightChangeTotalFlat");
  }

  function titleWithPercent(text, pct, hidden) {
    if (pct === null || pct === undefined) return text;
    return text + " · " + pctOrMask(pct, hidden, true);
  }

  function insightView(insight, snapshot) {
    const hidden = state.hideAmounts;
    const kickerFor = function (kind) {
      if (kind === "structure") return t("sectionStructure");
      if (kind === "rhythm") return t("sectionRhythm");
      if (kind === "months") return t("sectionMonths");
      return t("newestMonthKicker");
    };

    if (insight.id === "month.change") {
      const dec = insight.topDecrease;
      const inc = insight.topIncrease;
      let title;
      if (dec) {
        title = titleWithPercent(
          t("insightChangeDownTitle", { category: catName(dec.category), amount: displayMoney(Math.abs(dec.deltaMinor), hidden) }),
          dec.percent,
          hidden
        );
      } else if (inc) {
        title = titleWithPercent(
          t("insightChangeUpTitle", { category: catName(inc.category), amount: displayMoney(Math.abs(inc.deltaMinor), hidden) }),
          inc.percent,
          hidden
        );
      } else {
        return null;
      }
      const totalChange = comparisonForInsightText(insight.totalDeltaMinor, hidden);
      let body;
      if (dec && inc) {
        body = t("insightChangeBothBody", { category: catName(inc.category), amount: displayMoney(Math.abs(inc.deltaMinor), hidden), totalChange: totalChange });
      } else {
        body = t("insightChangeNoOtherBody", { totalChange: totalChange });
      }
      return { kicker: kickerFor("change"), title: title, body: body };
    }

    if (insight.id === "topCategory") {
      const tenths = shareTenths(snapshot, insight.category);
      return {
        kicker: kickerFor("structure"),
        title: t("insightTopTitle", { category: catName(insight.category) }),
        body: t("insightTopBody", { share: formatShareTenths(tenths) })
      };
    }

    if (insight.id === "streak") {
      const entry = insight.entries[0];
      const start = formatPeriodTitle("month", entry.months[0]);
      const end = formatPeriodTitle("month", entry.months[entry.months.length - 1]);
      return {
        kicker: kickerFor("rhythm"),
        title: t("insightStreakTitle", { category: catName(entry.category), count: entry.values.length - 1 }),
        body: t("insightStreakBody", { start: start, end: end })
      };
    }

    if (insight.id === "frequency") {
      const titleKey = insight.delta > 0 ? "insightFreqUpTitle" : insight.delta < 0 ? "insightFreqDownTitle" : "insightFreqFlatTitle";
      return {
        kicker: kickerFor("rhythm"),
        title: t(titleKey, { count: fmtCount(Math.abs(insight.delta)) }),
        body: t("insightFreqBody", { current: fmtCount(insight.currentCount), previous: fmtCount(insight.previousCount) })
      };
    }

    if (insight.id === "year.change") {
      const target = insight.totalDeltaMinor >= 0 ? insight.topIncrease : insight.topDecrease;
      if (!target) return null;
      const isUp = insight.totalDeltaMinor >= 0;
      const title = t(isUp ? "insightYearUpTitle" : "insightYearDownTitle", { category: catName(target.category) });
      const body = t(isUp ? "insightYearUpBody" : "insightYearDownBody", {
        amount: displayMoney(Math.abs(insight.totalDeltaMinor), hidden),
        percent: insight.totalPercent === null ? "—" : pctOrMask(insight.totalPercent, hidden, true),
        category: catName(target.category),
        categoryAmount: displayMoney(Math.abs(target.deltaMinor), hidden)
      });
      return { kicker: kickerFor("change"), title: title, body: body };
    }

    if (insight.id === "year.months") {
      const high = insight.highest;
      const low = insight.lowest;
      return {
        kicker: kickerFor("months"),
        title: t("insightYearExtremesTitle", { high: formatMonthOnly(high.month) }),
        body: t("insightYearExtremesMoney", {
          highAmount: displayMoney(high.expenseMinor, hidden),
          lowAmount: displayMoney(low.expenseMinor, hidden)
        })
      };
    }

    if (insight.id === "year.recordPeak") {
      const peak = insight.month;
      return {
        kicker: kickerFor("rhythm"),
        title: t("insightYearPeakTitle", { month: formatMonthOnly(peak.month) }),
        body: t("insightYearPeakBody", { totalDays: fmtCount(snapshot.recordDayCount), month: formatMonthOnly(peak.month), days: fmtCount(peak.recordDays) })
      };
    }

    return null;
  }

  function primaryInsight(snapshot) {
    const priorities = snapshot.kind === "month"
      ? ["month.change", "topCategory"]
      : ["year.change", "topCategory"];
    for (let i = 0; i < priorities.length; i += 1) {
      const item = snapshot.insights.find(function (insight) { return insight.id === priorities[i]; });
      if (item) return item;
    }
    return null;
  }

  function secondaryInsights(snapshot, primary) {
    const excluded = primary ? primary.id : "";
    const priority = snapshot.kind === "month"
      ? ["streak", "topCategory", "frequency"]
      : ["year.months", "year.recordPeak", "topCategory"];
    const result = [];
    priority.forEach(function (id) {
      if (id === excluded) return;
      const item = snapshot.insights.find(function (insight) { return insight.id === id; });
      if (item) result.push(item);
    });
    return result.slice(0, 2);
  }

  function summaryStripHTML(snapshot, includeExpense) {
    const hidden = state.hideAmounts;
    const totals = snapshot.totals;
    const expenseBlock = includeExpense
      ? '<div><span>' + t("summaryExpense") + "</span><strong>" + (hidden ? MASK : fmtExpenseSigned(totals.expenseMinor)) + "</strong></div>"
      : "";
    return (
      '<div class="summary-strip">' +
      '<div><span>' + t("summaryIncome") + "</span><strong>" + displayMoney(totals.incomeMinor, hidden) + "</strong></div>" +
      expenseBlock +
      '<div><span>' + t("summaryNet") + "</span><strong" + (totals.netMinor < 0 ? ' class="negative"' : "") + ">" + displayMoney(totals.netMinor, hidden) + "</strong></div>" +
      "</div>"
    );
  }

  function heroSummaryHTML(snapshot) {
    const hidden = state.hideAmounts;
    const totals = snapshot.totals;
    return (
      '<section class="hero-block">' +
      '<div class="hero-topline"><span class="eyebrow">' + t("expenseLabel") + '</span><span class="base-currency">' + t("currencyLabel", { currency: snapshot.baseCurrency }) + "</span></div>" +
      '<p class="hero-amount' + (hidden ? " is-masked" : "") + '" data-amount-hidden="' + (hidden ? "true" : "false") + '">' + displayMoney(totals.expenseMinor, hidden) + "</p>" +
      comparisonText(snapshot, hidden) +
      '<div class="summary-two">' +
      '<div><span>' + t("incomeLabel") + "</span><strong>" + displayMoney(totals.incomeMinor, hidden) + "</strong></div>" +
      '<div><span>' + t("netLabel") + "</span><strong" + (totals.netMinor < 0 ? ' class="negative"' : "") + ">" + displayMoney(totals.netMinor, hidden) + "</strong></div>" +
      "</div>" +
      '<p class="hero-meta">' + t("includedCountLine", { count: fmtCount(totals.expenseCount), days: fmtCount(snapshot.recordDayCount) }) + "</p>" +
      "</section>"
    );
  }

  function storyHTML(insight, snapshot, variant) {
    if (!insight) return "";
    const view = insightView(insight, snapshot);
    if (!view) return "";
    return (
      '<article class="story-block' + (variant ? " " + variant : "") + '">' +
      '<div class="story-head"><span class="story-kicker">' + view.kicker + "</span>" +
      '<button type="button" class="text-button small" data-action="open-evidence" data-focus-key="view-evidence">' + t("viewEvidence") + "</button></div>" +
      '<h2 class="story-title">' + view.title + "</h2>" +
      '<p class="story-body">' + view.body + "</p>" +
      "</article>"
    );
  }

  function cuesHTML(snapshot, primary) {
    const items = secondaryInsights(snapshot, primary);
    if (!items.length) return "";
    let html = '<ul class="cue-list">';
    items.forEach(function (insight, index) {
      const view = insightView(insight, snapshot);
      if (!view) return;
      html += (
        '<li class="cue-item">' +
        '<span class="cue-number" aria-hidden="true">0' + (index + 1) + "</span>" +
        '<div><p class="cue-kicker">' + view.kicker + '</p><h3 class="cue-title">' + view.title + "</h3><p class=\"cue-body\">" + view.body + "</p></div>" +
        "</li>"
      );
    });
    html += "</ul>";
    return html;
  }

  function yearChartHTML(snapshot, detail) {
    const monthly = snapshot.monthly;
    if (!monthly || monthly.length !== 12) return "";
    const hidden = state.hideAmounts;
    const max = Math.max(1, Math.max.apply(null, monthly.map(function (month) { return Math.max(month.incomeMinor, month.expenseMinor); }))) * 1.08;
    const base = 119;
    const top = 14;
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
      if (!monthData.hasAny) {
        svg += '<line x1="' + (x - 5).toFixed(1) + '" y1="' + base + '" x2="' + (x + 5).toFixed(1) + '" y2="' + base + '" class="chart-no-record"></line>';
      } else {
        const incomeHeight = Math.max(1, (monthData.incomeMinor / max) * chartHeight);
        const expenseHeight = Math.max(1, (monthData.expenseMinor / max) * chartHeight);
        svg += '<rect x="' + (x - 9).toFixed(1) + '" y="' + (base - incomeHeight).toFixed(1) + '" width="7.5" height="' + incomeHeight.toFixed(1) + '" rx="1.6" class="chart-bar-income"></rect>';
        svg += '<rect x="' + (x + 1.5).toFixed(1) + '" y="' + (base - expenseHeight).toFixed(1) + '" width="7.5" height="' + expenseHeight.toFixed(1) + '" rx="1.6" class="chart-bar-expense"></rect>';
      }
      svg += '<text x="' + x.toFixed(1) + '" y="146" text-anchor="middle" class="chart-month-label">' + label + "</text>";
    });
    if (detail && !hidden) {
      svg += '<text x="3" y="' + (base - chartHeight + 4).toFixed(1) + '" class="chart-scale-label">' + fmtMoney(Math.round(max), snapshot.baseCurrency) + "</text>";
      svg += '<text x="3" y="' + (base - 2) + '" class="chart-scale-label">' + fmtMoney(0, snapshot.baseCurrency) + "</text>";
    }
    svg += "</g></svg>";

    const caption = snapshot.isComplete
      ? t("chartCaption")
      : t("chartCaptionIncomplete", { date: formatMonthDay(snapshot.asOf) });
    const tableRows = monthly.map(function (monthData) {
      const monthLabel = formatPeriodTitle("month", monthData.key);
      let incomeText;
      let expenseText;
      if (!monthData.hasAny) {
        incomeText = t("chartTableNoRecord");
        expenseText = t("chartTableNoRecord");
      } else if (hidden) {
        incomeText = MASK;
        expenseText = MASK;
      } else {
        incomeText = fmtMoney(monthData.incomeMinor, snapshot.baseCurrency);
        expenseText = fmtMoney(monthData.expenseMinor, snapshot.baseCurrency);
      }
      return "<tr><th scope=\"row\">" + monthLabel + "</th><td>" + incomeText + "</td><td>" + expenseText + "</td></tr>";
    }).join("");
    return (
      '<figure class="year-chart' + (detail ? " is-detail" : "") + '">' +
      '<div class="chart-legend"><span><i class="legend-swatch income"></i>' + t("incomeLabel") + '</span><span><i class="legend-swatch expense"></i>' + t("expenseLabel") + "</span></div>" +
      svg +
      '<figcaption id="year-chart-caption">' + caption + "</figcaption>" +
      '<details class="chart-table"><summary>' + t("chartTableCaption") + "</summary>" +
      '<table><thead><tr><th scope="col">' + t("chartTableMonth") + '</th><th scope="col">' + t("chartTableIncome") + '</th><th scope="col">' + t("chartTableExpense") + "</th></tr></thead><tbody>" + tableRows + "</tbody></table></details>" +
      "</figure>"
    );
  }

  function categoryRowIcon(categoryId) {
    const meta = M.CATEGORY_META[categoryId] || { icon: "info", color: "#8C8580" };
    return '<span class="category-icon" style="--cat-color:' + meta.color + ";--cat-bg:" + meta.color + '22" aria-hidden="true">' + icon(meta.icon, 19) + "</span>";
  }

  function categoryStructureHTML(snapshot) {
    if (!snapshot.categories.length) {
      return '<p class="section-note">' + t(snapshot.totals.expenseMinor === 0 ? "noExpenseStructure" : "noExpenseStructure") + "</p>";
    }
    const shares = allocateShares(snapshot.categories);
    const hidden = state.hideAmounts;
    let rows = "";
    snapshot.categories.forEach(function (row) {
      const tenths = shares[row.id] || 0;
      rows += (
        '<li class="category-row" data-category="' + row.id + '">' +
        categoryRowIcon(row.id) +
        '<div class="category-main">' +
        '<div class="category-heading"><span class="category-name">' + catName(row.id) + '</span><span class="category-share">' + formatShareTenths(tenths) + "</span></div>" +
        '<div class="category-track" aria-hidden="true"><span style="width:' + (tenths / 10).toFixed(1) + '%"></span></div>' +
        '<div class="category-amount">' + displayMoney(row.amountMinor, hidden) + "</div>" +
        "</div>" +
        "</li>"
      );
    });
    return '<ul class="category-list">' + rows + "</ul>";
  }

  function changeListHTML(snapshot) {
    const c = snapshot.comparison;
    if (!c) return "";
    const changes = c.categoryChanges.filter(function (change) { return change.deltaMinor !== 0; }).slice(0, 4);
    if (!changes.length) return '<p class="section-note">' + t("noChanges") + "</p>";
    const hidden = state.hideAmounts;
    let rows = "";
    changes.forEach(function (change) {
      let detail;
      if (change.kind === "new") {
        detail = t("changeNew") + " · " + displayMoney(change.currentMinor, hidden);
      } else if (change.kind === "notRecorded") {
        detail = t("changeNotRecorded") + " · " + displayMoney(change.previousMinor, hidden);
      } else {
        detail = displayMoney(change.previousMinor, hidden) + " → " + displayMoney(change.currentMinor, hidden);
        if (change.percent !== null) detail += " · " + pctOrMask(change.percent, hidden, true);
      }
      rows += (
        '<li class="change-row">' +
        categoryRowIcon(change.category) +
        '<div class="change-main">' +
        '<div class="change-heading"><span class="change-name">' + catName(change.category) + '</span><span class="change-delta ' + (change.deltaMinor > 0 ? "is-up" : "is-down") + '">' + displayDelta(change.deltaMinor, hidden) + "</span></div>" +
        '<p class="change-detail">' + detail + "</p>" +
        "</div></li>"
      );
    });
    return '<ul class="change-list">' + rows + "</ul>";
  }

  function factsGridHTML(snapshot) {
    const hidden = state.hideAmounts;
    const totals = snapshot.totals;
    let html = '<div class="facts-grid">';
    html += '<div class="fact-cell"><span>' + t("recordDaysLabel") + '</span><strong>' + fmtCount(snapshot.recordDayCount) + " " + t("daysUnit") + "</strong></div>";
    html += '<div class="fact-cell"><span>' + t("expenseCountLabel") + '</span><strong>' + fmtCount(totals.expenseCount) + " " + t("recordsUnit") + "</strong></div>";
    html += '<div class="fact-cell"><span>' + t("incomeCountLabel") + '</span><strong>' + fmtCount(totals.incomeCount) + " " + t("recordsUnit") + "</strong></div>";
    if (snapshot.maxExpense) {
      html += '<div class="fact-cell"><span>' + t("maxExpenseLabel") + "</span><strong>" + displayMoney(snapshot.maxExpense.amountMinor, hidden) + "</strong><p>" + catName(snapshot.maxExpense.category) + " · " + formatMonthDay(snapshot.maxExpense.date) + "</p></div>";
    }
    html += "</div>";
    return html;
  }

  function unconvertedHTML(snapshot) {
    if (!snapshot.unconverted.length) return "";
    let items = "";
    snapshot.unconverted.forEach(function (row) {
      items += "<li><span>" + t(row.type === "income" ? "typeIncome" : "typeExpense") + "</span><strong>" + fmtMoney(row.amountMinor, row.currency) + "</strong><small>" + row.currency + " · " + fmtCount(row.count) + " " + t("recordsUnit") + "</small></li>";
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

  function stateBlockHTML(snapshot) {
    const kindKey = snapshot.kind;
    if (snapshot.state === "empty") {
      return (
        '<section class="state-block empty-state">' +
        emptyGlyph() +
        '<h2>' + t(kindKey === "month" ? "emptyMonthTitle" : "emptyYearTitle") + "</h2>" +
        '<p class="state-copy">' + t("emptyBody") + "</p>" +
        '<button type="button" class="btn-primary" data-action="prototype-only" data-focus-key="empty-add">' + t("emptyAction") + "</button>" +
        '<p class="state-note">' + t("emptyNote") + "</p>" +
        "</section>"
      );
    }
    if (snapshot.state === "unconvertedOnly") {
      return (
        '<section class="state-block">' +
        '<span class="state-symbol">' + icon("globe", 27) + "</span>" +
        "<h2>" + t("unconvertedOnlyTitle") + "</h2>" +
        '<p class="state-copy">' + t("unconvertedOnlyBody", { count: fmtCount(snapshot.totals.unconvertedCount) }) + "</p>" +
        unconvertedHTML(snapshot) +
        '<button type="button" class="btn-primary" data-action="prototype-only" data-focus-key="unconverted-action">' + t("unconvertedOnlyAction") + "</button>" +
        "</section>"
      );
    }
    if (snapshot.state === "single") {
      const only = snapshot.maxExpense || { amountMinor: snapshot.totals.expenseMinor, category: snapshot.categories[0] ? snapshot.categories[0].id : "", date: snapshot.effectiveEnd };
      return (
        '<section class="state-block single-state">' +
        "<h2>" + t(kindKey === "month" ? "singleMonthTitle" : "singleYearTitle") + "</h2>" +
        '<p class="state-copy">' + t("singleBody") + "</p>" +
        '<div class="single-fact">' +
        categoryRowIcon(only.category) +
        '<div class="single-fact-copy"><span>' + catName(only.category) + '</span><strong>' + displayMoney(only.amountMinor, state.hideAmounts) + '</strong><small>' + formatFullDate(only.date) + "</small></div>" +
        "</div>" +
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

  function entryStatusTag(snapshot) {
    if (snapshot.state === "empty") return t("entryEmptyTag");
    if (snapshot.state === "single") return t("entrySingleTag");
    return t("entryReadyTag");
  }

  function entryDescriptionText(snapshot) {
    let text;
    if (snapshot.state === "empty") {
      text = t("entryEmpty");
    } else if (snapshot.state === "single") {
      text = t("entrySingle", { count: fmtCount(snapshot.totals.allRecordCount) });
    } else {
      text = t("entryReady", { count: fmtCount(snapshot.totals.includedCount) });
    }
    if (snapshot.totals.unconvertedCount > 0) {
      if (text[text.length - 1] !== "。") text += " ";
      text += t("entryUnconverted", { count: fmtCount(snapshot.totals.unconvertedCount) });
    }
    return text;
  }

  function entryYearText(snapshot) {
    const period = formatPeriodTitle("year", snapshot.key);
    return snapshot.state === "empty" ? t("entryYearEmpty") : t("entryYearReady", { period: period });
  }

  function entryYearButtonHTML(yearSnapshot) {
    return (
      '<button type="button" class="entry-year-button" data-action="open-home" data-kind="year" data-focus-key="entry-year">' +
      '<span class="entry-year-title">' + t("entryYearTitle") + "</span>" +
      '<span class="entry-year-meta">' + entryYearText(yearSnapshot) + "</span>" +
      '<span class="entry-year-arrow" aria-hidden="true">' + icon("chevronRight", 18) + "</span>" +
      "</button>"
    );
  }

  function entryReviewBlockHTML(monthSnapshot, yearSnapshot) {
    const description = entryDescriptionText(monthSnapshot);
    if (state.direction === "b") {
      return (
        '<section class="b-entry-cover" aria-labelledby="entry-review-title">' +
        '<div class="b-entry-top"><span>' + t("bEyebrow") + '</span><span>' + formatMonthOnly(monthSnapshot.period.month) + "</span></div>" +
        '<h2 id="entry-review-title">' + t("bEntryMonth") + "</h2>" +
        '<p class="b-entry-body">' + t("bEntryBody") + "</p>" +
        '<p class="b-entry-described">' + description + "</p>" +
        '<button type="button" class="btn-primary" data-action="open-home" data-kind="month" data-focus-key="entry-month">' + t("entryOpenMonth") + " " + icon("arrowRight", 18) + "</button>" +
        "</section>" +
        '<div class="b-entry-year">' + entryYearButtonHTML(yearSnapshot) + "</div>"
      );
    }
    return (
      '<section class="entry-review entry-review-a" aria-labelledby="entry-review-title">' +
      '<div class="entry-review-top"><span class="eyebrow">' + t("reviewTag") + '</span><span class="entry-state-tag">' + entryStatusTag(monthSnapshot) + "</span></div>" +
      '<h2 id="entry-review-title">' + t("reviewTitle") + "</h2>" +
      '<p class="entry-review-copy">' + description + "</p>" +
      '<button type="button" class="btn-primary" data-action="open-home" data-kind="month" data-focus-key="entry-month">' + t("entryOpenMonth") + " " + icon("arrowRight", 18) + "</button>" +
      '<div class="entry-year-link">' + entryYearButtonHTML(yearSnapshot) + "</div>" +
      "</section>"
    );
  }

  function entryStatsHTML() {
    const defaults = defaultSnapshots();
    const monthSnapshot = defaults.month;
    const yearSnapshot = defaults.year;
    const noFigures = monthSnapshot.state === "empty" || monthSnapshot.state === "unconvertedOnly";
    const summary = noFigures
      ? '<p class="summary-empty">' + t("summaryEmpty") + "</p>"
      : summaryStripHTML(monthSnapshot, true);
    return (
      '<div class="app-scroll entry-scroll">' +
      '<header class="entry-head">' +
      '<h1 tabindex="-1" data-focus-heading>' + t("analyticsTitle") + "</h1>" +
      '<div class="entry-period-row"><span class="entry-period">' + formatPeriodTitle("month", monthSnapshot.key) + "</span>" + statusPill(monthSnapshot) + "</div>" +
      "</header>" +
      summary +
      entryReviewBlockHTML(monthSnapshot, yearSnapshot) +
      '<p class="footnote">' + t("localOnlyFoot") + "</p>" +
      "</div>"
    );
  }

  function meRowHTML(iconName, title, detail, key, cssClass) {
    return (
      '<button type="button" class="me-row' + (cssClass ? " " + cssClass : "") + '" data-action="prototype-only" data-focus-key="me-' + key + '">' +
      '<span class="me-row-icon" aria-hidden="true">' + icon(iconName, 20) + "</span>" +
      '<span class="me-row-copy"><span class="me-row-title">' + title + '</span><span class="me-row-detail">' + detail + "</span></span>" +
      '<span class="me-row-arrow" aria-hidden="true">' + icon("chevronRight", 18) + "</span>" +
      "</button>"
    );
  }

  function meReviewRowHTML(monthSnapshot) {
    let subtitle;
    if (monthSnapshot.state === "empty") subtitle = t("entryMeSubtitleEmpty");
    else if (monthSnapshot.state === "single") subtitle = t("entryMeSubtitleSingle");
    else subtitle = t("entryMeSubtitleReady", { period: formatPeriodTitle("month", monthSnapshot.key) });
    return (
      '<button type="button" class="me-review-row" data-action="open-home" data-kind="month" data-focus-key="me-review">' +
      '<span class="me-review-icon" aria-hidden="true">' + icon("book", 21) + "</span>" +
      '<span class="me-row-copy"><span class="me-row-title">' + t("reviewTag") + '</span><span class="me-row-detail">' + subtitle + '</span><span class="me-row-helper">' + t("entryMeHelper") + "</span></span>" +
      '<span class="me-row-arrow" aria-hidden="true">' + icon("chevronRight", 19) + "</span>" +
      "</button>"
    );
  }

  function entryMeHTML() {
    const monthSnapshot = defaultSnapshots().month;
    const reviewBlock = state.direction === "b"
      ? '<div class="me-b-review">' + meReviewRowHTML(monthSnapshot) + "</div>"
      : '<section class="me-section me-review-section" aria-labelledby="me-review-heading"><h2 id="me-review-heading" class="me-section-title">' + t("reviewTag") + "</h2>" + meReviewRowHTML(monthSnapshot) + "</section>";
    return (
      '<div class="app-scroll entry-scroll me-scroll">' +
      '<header class="entry-head me-head"><h1 tabindex="-1" data-focus-heading>' + t("meTitle") + "</h1></header>" +
      reviewBlock +
      '<section class="me-section" aria-labelledby="me-section-bookkeeping">' +
      '<h2 id="me-section-bookkeeping" class="me-section-title">' + t("meSectionBookkeeping") + "</h2>" +
      '<div class="me-group">' +
      meRowHTML("grid", t("meRowCategories"), t("meRowCategoriesDetail"), "categories") +
      meRowHTML("store", t("meRowMerchants"), t("meRowMerchantsDetail"), "merchants") +
      meRowHTML("tag", t("meRowTags"), t("meRowTagsDetail"), "tags") +
      "</div></section>" +
      '<section class="me-section" aria-labelledby="me-section-data">' +
      '<h2 id="me-section-data" class="me-section-title">' + t("meSectionData") + "</h2>" +
      '<div class="me-group">' +
      meRowHTML("archive", t("meRowData"), t("meRowDataDetail"), "data") +
      meRowHTML("globe", t("meRowCurrency"), t("meRowCurrencyDetail"), "currency") +
      meRowHTML("sun", t("meRowAppearance"), t("meRowAppearanceDetail"), "appearance") +
      "</div></section>" +
      '<p class="footnote">' + t("localOnlyFoot") + "</p>" +
      "</div>"
    );
  }

  function tabbarHTML() {
    const active = state.screen === "entry-me" ? "me" : "charts";
    function item(key, iconName, label) {
      const isActive = key === active;
      return (
        '<button type="button" class="tab-item' + (isActive ? " is-active" : "") + '" data-action="' + (key === "charts" || key === "me" ? "tab-" + key : "prototype-tab") + '" data-focus-key="tab-' + key + '"' + (isActive ? ' aria-current="page"' : "") + ">" +
        icon(iconName, 22) + "<span>" + label + "</span></button>"
      );
    }
    return (
      '<nav class="tabbar" aria-label="' + t("tabbarLabel") + '">' +
      item("transactions", "list", t("tabTransactions")) +
      item("charts", "bars", t("tabCharts")) +
      item("add", "plus", t("tabAdd")) +
      item("me", "me", t("tabMe")) +
      "</nav>"
    );
  }

  function detailSectionHTML(id, title, body, note) {
    return (
      '<section class="detail-section" data-section="' + id + '" aria-labelledby="section-' + id + '">' +
      '<div class="section-heading"><h2 id="section-' + id + '">' + title + "</h2></div>" +
      (note ? '<p class="section-note">' + note + "</p>" : "") +
      body +
      "</section>"
    );
  }

  function detailNarrativesHTML(snapshot, ids) {
    const views = [];
    ids.forEach(function (id) {
      const insight = snapshot.insights.find(function (item) { return item.id === id; });
      if (!insight) return;
      const view = insightView(insight, snapshot);
      if (view) views.push(view);
    });
    if (!views.length) return "";
    let html = '<div class="detail-narratives">';
    views.forEach(function (view) {
      html += '<div class="detail-narrative"><p class="story-kicker">' + view.kicker + '</p><h3>' + view.title + '</h3><p>' + view.body + "</p></div>";
    });
    html += "</div>";
    return html;
  }

  function sentenceJoin(title, body) {
    const clean = String(title).replace(/[.。]$/, "");
    return state.lang === "en" ? clean + ". " + body : clean + "，" + body;
  }

  function detailChangesHTML(snapshot) {
    if (!snapshot.comparison) return "";
    const insightId = snapshot.kind === "month" ? "month.change" : "year.change";
    let body = detailNarrativesHTML(snapshot, [insightId]);
    body += changeListHTML(snapshot);
    body += '<button type="button" class="text-button small detail-evidence-link" data-action="open-evidence" data-focus-key="view-evidence-detail">' + t("viewEvidence") + "</button>";
    return detailSectionHTML("changes", t("sectionChanges"), body, t("changesNote"));
  }

  function detailStructureHTML(snapshot) {
    let body = "";
    if (snapshot.totals.expenseMinor > 0) {
      const top = snapshot.insights.find(function (item) { return item.id === "topCategory"; });
      if (top) {
        const view = insightView(top, snapshot);
        if (view) body += '<p class="top-category-line">' + sentenceJoin(view.title, view.body) + "</p>";
      }
    }
    body += categoryStructureHTML(snapshot);
    return detailSectionHTML("structure", t("sectionStructure"), body, t("structureNote"));
  }

  function detailRhythmHTML(snapshot) {
    let body = factsGridHTML(snapshot);
    const ids = snapshot.kind === "month" ? ["streak", "frequency"] : ["year.months", "year.recordPeak"];
    body += detailNarrativesHTML(snapshot, ids);
    return detailSectionHTML("rhythm", t("sectionRhythm"), body, t("yearRecordPeakNote"));
  }

  function merchantsHTML(snapshot) {
    if (!snapshot.merchants.length) return "";
    let rows = "";
    snapshot.merchants.forEach(function (merchant, index) {
      rows += (
        '<li class="merchant-row">' +
        '<span class="merchant-rank" aria-hidden="true">' + (index + 1) + "</span>" +
        '<span class="merchant-name">' + merchantName(merchant.key) + "</span>" +
        '<span class="merchant-count">' + fmtCount(merchant.count) + " " + t("recordsUnit") + "</span>" +
        '<span class="merchant-amount">' + displayMoney(merchant.amountMinor, state.hideAmounts) + "</span>" +
        "</li>"
      );
    });
    return detailSectionHTML("merchants", t("sectionMerchants"), '<ol class="merchant-list">' + rows + "</ol>", t("merchantsNote"));
  }

  function basisSectionHTML(snapshot) {
    return detailSectionHTML(
      "basis",
      t("sectionBasis"),
      '<p class="section-note">' + t("includedRecordLine", { included: fmtCount(snapshot.totals.includedCount), all: fmtCount(snapshot.totals.allRecordCount) }) +
      " " + (snapshot.isComplete ? t("statusComplete") : t("statusThrough", { date: formatMonthDay(snapshot.asOf) })) + "</p>" +
      '<p class="section-note">' + t("snapshotNote", { currency: snapshot.baseCurrency }) + "</p>" +
      '<p class="section-note">' + t("categoriesNote") + "</p>" +
      '<button type="button" class="text-button small detail-evidence-link" data-action="open-evidence" data-focus-key="view-evidence-detail">' + t("viewEvidence") + "</button>"
    );
  }

  function yearChartSectionHTML(snapshot) {
    return (
      '<section class="detail-section detail-chart-section" data-section="months" aria-labelledby="section-months">' +
      '<div class="section-heading"><h2 id="section-months">' + t("sectionMonths") + "</h2></div>" +
      yearChartHTML(snapshot, true) +
      "</section>"
    );
  }

  function detailTabsHTML() {
    function tab(id, label) {
      return '<label class="seg-option"><input type="radio" name="detail-tab" value="' + id + '" data-change="detail-tab" data-focus-key="detail-' + id + '"' + (state.detailTab === id ? " checked" : "") + '><span>' + label + "</span></label>";
    }
    return (
      '<fieldset class="segmented chapter-switch">' +
      '<legend class="visually-hidden">' + t("bDetailTabsLabel") + "</legend>" +
      tab("changes", t("bTabChanges")) + tab("places", t("bTabPlaces")) + tab("rhythm", t("bTabRhythm")) +
      "</fieldset>"
    );
  }

  function detailContentHTML(snapshot) {
    if (snapshot.state !== "ready" || snapshot.totals.expenseMinor === 0) {
      return stateBlockHTML(snapshot);
    }
    const isYear = snapshot.kind === "year";
    if (state.direction === "a") {
      let html = "";
      if (isYear) html += yearChartSectionHTML(snapshot);
      html += detailChangesHTML(snapshot);
      html += detailStructureHTML(snapshot);
      html += detailRhythmHTML(snapshot);
      if (isYear) html += merchantsHTML(snapshot);
      html += unconvertedHTML(snapshot);
      html += basisSectionHTML(snapshot);
      return html;
    }
    let html = "";
    if (state.detailTab === "changes") {
      html += detailChangesHTML(snapshot) || detailStructureHTML(snapshot);
    } else if (state.detailTab === "places") {
      html += detailStructureHTML(snapshot);
      html += factsGridHTML(snapshot);
    } else {
      if (isYear) html += yearChartSectionHTML(snapshot);
      html += factsGridHTML(snapshot);
      html += detailNarrativesHTML(snapshot, isYear ? ["year.months", "year.recordPeak"] : ["streak", "frequency"]);
      if (isYear) html += merchantsHTML(snapshot);
    }
    html += unconvertedHTML(snapshot);
    html += basisSectionHTML(snapshot);
    return html;
  }

  function shareAmountLine(snapshot) {
    if (!state.share.includeAmounts) return t("shareCardAmountHidden");
    return t("shareCardTotal", { amount: fmtMoney(snapshot.totals.expenseMinor, snapshot.baseCurrency) });
  }

  function shareChangeLine(snapshot) {
    if (!state.share.includeAmounts) return "";
    const c = snapshot.comparison;
    if (!c || !c.hasComparableExpense) return "";
    if (c.expenseDeltaMinor === 0) return t("shareCardVersusFlat");
    if (c.expensePercent === null) return "";
    const key = c.expenseDeltaMinor > 0 ? "shareCardVersusUp" : "shareCardVersusDown";
    return t(key, { percent: fmtPercent(Math.abs(c.expensePercent), false) });
  }

  function shareCategoryLines(snapshot) {
    if (!state.share.includeCategories) return "";
    const c = snapshot.comparison;
    const parts = [];
    let down = null;
    let up = null;
    if (c) {
      down = c.categoryChanges.filter(function (row) { return row.deltaMinor < 0; }).sort(function (a, b) { return a.deltaMinor - b.deltaMinor; })[0] || null;
      up = c.categoryChanges.filter(function (row) { return row.deltaMinor > 0; }).sort(function (a, b) { return b.deltaMinor - a.deltaMinor; })[0] || null;
    }
    if (down) {
      parts.push(state.share.includeAmounts
        ? t("shareCardCategoryLess", { category: catName(down.category), amount: fmtMoney(Math.abs(down.deltaMinor), snapshot.baseCurrency) })
        : t("shareCardCategoryDown", { category: catName(down.category) }));
    }
    if (up) {
      parts.push(state.share.includeAmounts
        ? t("shareCardCategoryMore", { category: catName(up.category), amount: fmtMoney(Math.abs(up.deltaMinor), snapshot.baseCurrency) })
        : t("shareCardCategoryUp", { category: catName(up.category) }));
    }
    if (parts.length) return parts.join(" · ");
    if (snapshot.categories.length) {
      const top = snapshot.categories[0];
      const tenths = shareTenths(snapshot, top.id);
      return catName(top.id) + " · " + formatShareTenths(tenths);
    }
    return "";
  }

  function shareCardHTML(snapshot) {
    const isMonth = snapshot.kind === "month";
    const monthName = isMonth ? formatMonthOnly(snapshot.period.month) : "";
    const title = state.direction === "b"
      ? t(isMonth ? "shareCardTitleMonth" : "shareCardTitleYear", { month: monthName })
      : t(isMonth ? "shareCardHeadlineMonth" : "shareCardHeadlineYear", { month: monthName });
    const palette = state.direction === "b" ? state.share.theme : "auto";
    const brand = state.share.includeBrand
      ? '<div class="share-card-brand">' + brandMark(20) + "<span>" + t("shareBrandLine") + "</span></div>"
      : "";
    const change = shareChangeLine(snapshot);
    const categories = shareCategoryLines(snapshot);
    return (
      '<article class="share-card dir-' + state.direction + (state.share.includeAmounts ? " has-amounts" : " no-amounts") + '" data-palette="' + palette + '" data-has-amounts="' + (state.share.includeAmounts ? "true" : "false") + '" aria-labelledby="share-card-title">' +
      brand +
      '<div class="share-card-meta"><span>' + t(isMonth ? "shareCardKickerMonth" : "shareCardKickerYear") + "</span><span>" + formatPeriodTitle(snapshot.kind, snapshot.key) + "</span></div>" +
      '<h2 class="share-card-title" id="share-card-title">' + title + "</h2>" +
      '<div class="share-card-rule" aria-hidden="true"></div>' +
      '<p class="share-card-amount">' + shareAmountLine(snapshot) + "</p>" +
      (change ? '<p class="share-card-change">' + change + "</p>" : "") +
      (categories ? '<p class="share-card-categories">' + categories + "</p>" : "") +
      '<div class="share-card-footer"><span>' + t("shareCardFooter") + "</span><span aria-hidden=\"true\">↗</span></div>" +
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

  function shareThemeSwitchHTML() {
    function option(value, label) {
      return '<label class="seg-option"><input type="radio" name="share-theme" value="' + value + '" data-change="share-theme" data-focus-key="share-theme-' + value + '"' + (state.share.theme === value ? " checked" : "") + '><span>' + label + "</span></label>";
    }
    return (
      '<fieldset class="segmented share-theme-switch">' +
      '<legend class="visually-hidden">' + t("shareThemeLabel") + "</legend>" +
      option("paper", t("shareThemePaper")) + option("pine", t("shareThemePine")) + option("ink", t("shareThemeInk")) +
      "</fieldset>"
    );
  }

  function shareScreenHTML(snapshot) {
    const topbar = '<header class="report-top">' +
      '<button type="button" class="icon-button" data-action="back" data-focus-key="back" aria-label="' + t("back") + '">' + icon("chevronLeft", 23) + "</button>" +
      "</header>";
    if (snapshot.state !== "ready") {
      return '<div class="app-scroll share-scroll">' + topbar +
        '<header class="share-head"><h1 tabindex="-1" data-focus-heading>' + t("shareTitle") + "</h1></header>" +
        stateBlockHTML(snapshot) +
        '<p class="footnote">' + t("localOnlyFoot") + "</p>" +
        "</div>";
    }
    return (
      '<div class="app-scroll share-scroll">' +
      topbar +
      '<header class="share-head"><p class="eyebrow">' + t("shareTitle") + '</p><h1 tabindex="-1" data-focus-heading>' + formatPeriodTitle(snapshot.kind, snapshot.key) + "</h1>" +
      '<p class="share-subtitle">' + t("shareSubtitle") + "</p></header>" +
      '<section class="share-preview" aria-label="' + t("sharePreviewLabel") + '">' + shareCardHTML(snapshot) + "</section>" +
      '<section class="share-options" aria-labelledby="share-options-title">' +
      '<div class="section-heading"><h2 id="share-options-title">' + t("shareSettings") + "</h2></div>" +
      '<div class="option-list">' +
      shareOptionRow("includeAmounts", t("shareToggleAmounts"), state.share.includeAmounts) +
      shareOptionRow("includeCategories", t("shareToggleCategories"), state.share.includeCategories) +
      shareOptionRow("includeBrand", t("shareToggleBrand"), state.share.includeBrand) +
      "</div>" +
      (state.direction === "b"
        ? '<div class="share-theme-row"><span class="option-copy">' + t("shareThemeLabel") + "</span>" + shareThemeSwitchHTML() + "</div>"
        : "") +
      '<p class="section-note">' + t("sharePrivateNote") + "</p>" +
      "</section>" +
      '<div class="share-actions">' +
      '<button type="button" class="btn-primary" data-action="share-download" data-focus-key="share-download">' + icon("download", 18) + " " + t("shareSave") + "</button>" +
      '<button type="button" class="btn-secondary" data-action="share-system" data-focus-key="share-system">' + icon("share", 18) + " " + t("shareSystem") + "</button>" +
      "</div>" +
      '<p class="footnote">' + t("localOnlyFoot") + "</p>" +
      "</div>"
    );
  }

  function evidenceSheetHTML(snapshot) {
    const hidden = state.hideAmounts;
    const c = snapshot.comparison;
    const currentPeriod = formatPeriodTitle(snapshot.kind, snapshot.key) + " · " + formatDateRange(snapshot.period.start, snapshot.effectiveEnd);
    let previousPeriod = "";
    if (c) {
      previousPeriod = formatPeriodTitle(snapshot.kind, c.previous.key) + " · " + formatDateRange(c.previous.start, c.previous.end);
    }
    let evidence = "";
    evidence += '<div class="evidence-periods">' +
      '<div><span>' + t("currentLabel") + "</span><strong>" + currentPeriod + "</strong></div>" +
      (c ? '<div><span>' + t("previousLabel") + "</span><strong>" + previousPeriod + "</strong></div>" : "") +
      "</div>";
    evidence += '<div class="evidence-tags"><span>' + t("evidenceIncluded", { count: fmtCount(snapshot.totals.includedCount) }) + "</span>" +
      (snapshot.totals.unconvertedCount > 0 ? '<span class="evidence-excluded">' + t("evidenceUnconverted", { count: fmtCount(snapshot.totals.unconvertedCount) }) + "</span>" : "") +
      "</div>";
    if (c) {
      let totalLine = t("evidenceTotal", {
        previous: displayMoney(c.previousExpenseMinor, hidden),
        current: displayMoney(snapshot.totals.expenseMinor, hidden),
        delta: displayDelta(c.expenseDeltaMinor, hidden)
      });
      if (c.expensePercent !== null) totalLine += " · " + pctOrMask(c.expensePercent, hidden, true);
      evidence += '<p class="evidence-equation">' + totalLine + "</p>";
      let topChange = null;
      if (snapshot.kind === "month") {
        const primary = snapshot.insights.find(function (insight) { return insight.id === "month.change"; });
        if (primary) topChange = primary.topDecrease || primary.topIncrease;
      } else {
        const primary = snapshot.insights.find(function (insight) { return insight.id === "year.change"; });
        if (primary) topChange = snapshot.totals.expenseMinor >= c.previousExpenseMinor ? primary.topIncrease : primary.topDecrease;
      }
      if (topChange) {
        evidence += '<p class="evidence-equation evidence-category">' + t("evidenceCategoryChange", {
          category: catName(topChange.category),
          previous: displayMoney(topChange.previousMinor, hidden),
          current: displayMoney(topChange.currentMinor, hidden),
          delta: displayDelta(topChange.deltaMinor, hidden)
        }) + "</p>";
      }
    } else {
      evidence += '<p class="evidence-equation">' + t("expenseLabel") + "：" + displayMoney(snapshot.totals.expenseMinor, hidden) + "</p>";
      if (!snapshot.isComplete) evidence += '<p class="section-note">' + t(snapshot.kind === "month" ? "incompleteMonthBody" : "incompleteYearBody") + "</p>";
    }
    const formulas = [];
    if (c) {
      formulas.push(t("formulaChange"), t("formulaPercent"), t("formulaCategory"));
    } else {
      formulas.push(t("formulaChange"));
    }
    return (
      '<div class="sheet-layer" data-sheet-scrim>' +
      '<section class="sheet" role="dialog" aria-modal="true" aria-labelledby="sheet-title">' +
      '<div class="sheet-grabber" aria-hidden="true"></div>' +
      '<div class="sheet-head"><p class="eyebrow">' + t("reviewTag") + '</p><button type="button" class="icon-button sheet-close" data-action="close-sheet" data-focus-key="sheet-close" aria-label="' + t("close") + '">' + icon("close", 21) + "</button></div>" +
      '<h2 id="sheet-title" tabindex="-1">' + t("evidenceTitle") + "</h2>" +
      '<p class="sheet-intro">' + t("evidenceIntro") + "</p>" +
      evidence +
      '<div class="formula-box"><h3>' + t("evidenceTitle") + "</h3><ul>" +
      formulas.map(function (formula) { return "<li>" + formula + "</li>"; }).join("") +
      "</ul></div>" +
      '<p class="sheet-source">' + t("formulaSource") + "</p>" +
      "</section>" +
      "</div>"
    );
  }

  function homeScreenHTML(snapshot) {
    let content = reportTopbar(snapshot) + reportHeaderHTML(snapshot, false) + periodNoticesHTML(snapshot);
    content += '<div class="review-body">';
    if (snapshot.state !== "ready" || snapshot.totals.expenseMinor === 0) {
      content += stateBlockHTML(snapshot);
      if (snapshot.state !== "unconvertedOnly") content += unconvertedHTML(snapshot);
    } else {
      const hero = heroSummaryHTML(snapshot);
      const primary = primaryInsight(snapshot);
      const story = storyHTML(primary, snapshot, "primary-story");
      const cues = state.direction === "a" ? cuesHTML(snapshot, primary) : "";
      const chart = snapshot.kind === "year" ? yearChartHTML(snapshot, false) : "";
      const detailLink = (
        '<div class="read-more-row">' +
        '<button type="button" class="read-more-button" data-action="open-detail" data-focus-key="open-detail">' + t("openDetail") + " " + icon("arrowRight", 18) + "</button>" +
        "</div>"
      );
      if (state.direction === "a") {
        content += hero + story + cues + chart + detailLink;
      } else {
        content += story + hero + chart + detailLink;
      }
      content += unconvertedHTML(snapshot);
      content += '<p class="footnote">' + t("netNote") + "</p>";
    }
    content += '<p class="footnote">' + t("localOnlyFoot") + "</p>";
    content += "</div>";
    return '<div class="app-scroll report-scroll">' + content + "</div>";
  }

  function detailScreenHTML(snapshot) {
    let content = reportTopbar(snapshot) + reportHeaderHTML(snapshot, true) + periodNoticesHTML(snapshot);
    if (snapshot.state === "ready" && snapshot.totals.expenseMinor > 0) {
      if (state.direction === "b") content += detailTabsHTML();
      content += '<div class="review-body detail-body">' + detailContentHTML(snapshot) + "</div>";
      content += '<p class="footnote">' + t("netNote") + "</p>";
    } else {
      content += '<div class="review-body">' + stateBlockHTML(snapshot) + unconvertedHTML(snapshot) + "</div>";
    }
    content += '<p class="footnote">' + t("localOnlyFoot") + "</p>";
    return '<div class="app-scroll report-scroll">' + content + "</div>";
  }

  function screenHTML(snapshot) {
    if (state.screen === "entry-stats") return entryStatsHTML();
    if (state.screen === "entry-me") return entryMeHTML();
    if (state.screen === "home") return homeScreenHTML(snapshot);
    if (state.screen === "detail") return detailScreenHTML(snapshot);
    return shareScreenHTML(snapshot);
  }

  const SHARE_PALETTES = {
    autoLight: { bg: "#FFFEFB", fg: "#17211E", muted: "#64716B", accent: "#1C564A", rule: "#DED8CA" },
    autoDark: { bg: "#181D1A", fg: "#F2F0E7", muted: "#A5B0AA", accent: "#8DCEAB", rule: "#3A453E" },
    paper: { bg: "#F8F2E5", fg: "#24312B", muted: "#6C766F", accent: "#295C4D", rule: "#D9CEBA" },
    pine: { bg: "#21483D", fg: "#F7F0DD", muted: "#CBD9CC", accent: "#F0C48B", rule: "#5A7566" },
    ink: { bg: "#1F1E1C", fg: "#F3EDE0", muted: "#B5AC9D", accent: "#E1B98C", rule: "#4A463E" }
  };

  function currentSharePalette() {
    if (state.direction === "b") return SHARE_PALETTES[state.share.theme] || SHARE_PALETTES.paper;
    return state.theme === "dark" ? SHARE_PALETTES.autoDark : SHARE_PALETTES.autoLight;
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
    lines.forEach(function (line, index) {
      ctx.fillText(line, x, y + index * lineHeight);
    });
    return y + lines.length * lineHeight;
  }

  function makeShareCanvas() {
    const snapshot = currentSnapshot();
    const palette = currentSharePalette();
    const canvas = document.createElement("canvas");
    canvas.width = 1080;
    canvas.height = 1350;
    const ctx = canvas.getContext("2d");
    const isMonth = snapshot.kind === "month";
    const monthName = isMonth ? formatMonthOnly(snapshot.period.month) : "";
    const period = formatPeriodTitle(snapshot.kind, snapshot.key);
    const serif = "'Iowan Old Style', 'New York', 'Songti SC', 'Noto Serif CJK SC', Georgia, serif";
    const sans = "'SF Pro Display', 'PingFang SC', 'Noto Sans CJK SC', 'Helvetica Neue', sans-serif";
    const title = state.direction === "b"
      ? t(isMonth ? "shareCardTitleMonth" : "shareCardTitleYear", { month: monthName })
      : t(isMonth ? "shareCardHeadlineMonth" : "shareCardHeadlineYear", { month: monthName });

    ctx.fillStyle = palette.bg;
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.fillStyle = palette.rule;
    ctx.fillRect(88, 86, 904, 2);

    let y = 128;
    if (state.share.includeBrand) {
      ctx.fillStyle = palette.accent;
      ctx.fillRect(88, y, 34, 34);
      ctx.fillStyle = palette.bg;
      ctx.fillRect(97, y + 8, 16, 2);
      ctx.fillRect(97, y + 14, 16, 2);
      ctx.fillRect(97, y + 20, 9, 2);
      ctx.fillStyle = palette.fg;
      ctx.font = "600 22px " + sans;
      ctx.textBaseline = "top";
      ctx.fillText(t("shareBrandLine"), 138, y + 5);
      y += 70;
    }

    ctx.fillStyle = palette.muted;
    ctx.font = "600 22px " + sans;
    ctx.textBaseline = "top";
    ctx.fillText(t(isMonth ? "shareCardKickerMonth" : "shareCardKickerYear"), 88, y);
    ctx.textAlign = "right";
    ctx.fillText(period, 992, y);
    ctx.textAlign = "left";
    y += 70;

    ctx.fillStyle = palette.fg;
    ctx.font = (state.direction === "b" ? "600 92px " : "700 86px ") + (state.direction === "b" ? serif : sans);
    y = drawCanvasLines(ctx, title, 84, y, 920, state.direction === "b" ? 112 : 104, 3);
    y += 42;
    ctx.fillStyle = palette.rule;
    ctx.fillRect(88, y, 904, 2);
    y += 58;

    ctx.fillStyle = state.share.includeAmounts ? palette.fg : palette.accent;
    ctx.font = (state.share.includeAmounts ? "600 64px " : "500 42px ") + sans;
    y = drawCanvasLines(ctx, shareAmountLine(snapshot), 88, y, 900, state.share.includeAmounts ? 78 : 58, 2);
    y += 20;

    const change = shareChangeLine(snapshot);
    if (change) {
      ctx.fillStyle = palette.muted;
      ctx.font = "500 34px " + sans;
      y = drawCanvasLines(ctx, change, 88, y, 900, 48, 2);
      y += 22;
    }

    const categories = shareCategoryLines(snapshot);
    if (categories) {
      ctx.fillStyle = palette.accent;
      ctx.font = "600 32px " + sans;
      y = drawCanvasLines(ctx, categories, 88, y, 900, 46, 3);
      y += 28;
    }

    ctx.fillStyle = palette.muted;
    ctx.font = "400 24px " + sans;
    const footerY = 1260;
    ctx.fillText(t("shareCardFooter"), 88, footerY);
    ctx.textAlign = "right";
    ctx.fillText(state.direction === "b" ? "B" : "A", 992, footerY);
    ctx.textAlign = "left";
    ctx.fillStyle = palette.rule;
    ctx.fillRect(88, 1224, 904, 2);

    return { canvas: canvas, snapshot: snapshot, filename: "personal-ledger-review-" + snapshot.key + "-" + state.direction + ".png" };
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

  function findFocusTarget(key) {
    if (!key) return null;
    return qs('[data-focus-key="' + key + '"]', els.appRoot) || qs('[data-focus-key="' + key + '"]', els.tabRoot);
  }

  function commit(options) {
    const opts = options || {};
    const previousScroller = qs(".app-scroll", els.appRoot);
    const previousScroll = previousScroller ? previousScroller.scrollTop : 0;
    const active = document.activeElement;
    const activeInPhone = !!(active && els.phoneScreen && els.phoneScreen.contains(active));
    const activeKey = activeInPhone && active.getAttribute ? active.getAttribute("data-focus-key") : null;
    const snapshot = currentSnapshot();

    applyStateToDocument(snapshot);
    els.appRoot.innerHTML = screenHTML(snapshot);
    els.tabRoot.innerHTML = state.screen === "entry-stats" || state.screen === "entry-me" ? tabbarHTML() : "";
    els.sheetRoot.innerHTML = state.sheet === "evidence" ? evidenceSheetHTML(snapshot) : "";
    els.appRoot.inert = state.sheet === "evidence";
    els.tabRoot.inert = state.sheet === "evidence";

    const scroller = qs(".app-scroll", els.appRoot);
    if (scroller) scroller.scrollTop = opts.preserveScroll ? previousScroll : 0;

    let target = null;
    if (state.sheet === "evidence") {
      target = qs('[data-focus-key="sheet-close"]', els.sheetRoot);
    } else if (opts.focusHeading) {
      target = qs("[data-focus-heading]", els.appRoot);
    } else {
      const wantedKey = opts.focusKey !== undefined ? opts.focusKey : activeKey;
      target = findFocusTarget(wantedKey);
    }
    if (target && typeof target.focus === "function") {
      target.focus({ preventScroll: true });
    }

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
    state.detailTab = "changes";
    state.sheet = null;
    commit({ focusHeading: true });
  }

  function closeSheet() {
    const triggerKey = state.returnFocusKey;
    state.sheet = null;
    state.returnFocusKey = null;
    commit({ preserveScroll: true, focusKey: triggerKey || null });
  }

  function goBack() {
    if (state.sheet) {
      closeSheet();
      return;
    }
    if (state.screen === "share") {
      state.screen = state.shareReturn === "detail" ? "detail" : "home";
    } else if (state.screen === "detail") {
      state.screen = "home";
    } else if (state.screen === "home") {
      state.screen = state.entryOrigin === "entry-me" ? "entry-me" : "entry-stats";
    } else {
      return;
    }
    state.sheet = null;
    commit({ focusHeading: true });
  }

  function stepPeriod(direction) {
    const snapshot = currentSnapshot();
    if (direction < 0 && !canGoPrevious(snapshot.kind, snapshot.key)) return;
    if (direction > 0 && !canGoNext(snapshot.kind, snapshot.key)) return;
    const target = direction < 0 ? previousKeyFor(snapshot.kind, snapshot.key) : nextKeyFor(snapshot.kind, snapshot.key);
    if (snapshot.kind === "month") state.monthKey = target;
    else state.year = Number(target);
    state.sheet = null;
    commit({ focusKey: direction < 0 ? "prev" : "next" });
  }

  function applyScenario(scenario) {
    state.scenario = oneOf(scenario, VALID_SCENARIOS, "complete");
    const defaults = M.getDefaultSelection(state.scenario);
    state.monthKey = defaults.month;
    state.year = defaults.year;
    state.detailTab = "changes";
    state.sheet = null;
    commit();
  }

  function applyPreset(name) {
    const complete = function () {
      state.scenario = "complete";
      state.monthKey = "2026-11";
      state.year = 2025;
      state.hideAmounts = false;
      state.sheet = null;
      state.detailTab = "changes";
    };
    if (name === "entry") {
      complete();
      state.screen = "entry-stats";
      state.entryOrigin = "entry-stats";
      state.kind = "month";
    } else if (name === "me") {
      complete();
      state.screen = "entry-me";
      state.entryOrigin = "entry-me";
      state.kind = "month";
    } else if (name === "month-home") {
      complete();
      state.screen = "home";
      state.kind = "month";
    } else if (name === "month-detail") {
      complete();
      state.screen = "detail";
      state.kind = "month";
    } else if (name === "year-home") {
      complete();
      state.screen = "home";
      state.kind = "year";
      state.year = 2025;
    } else if (name === "year-detail") {
      complete();
      state.screen = "detail";
      state.kind = "year";
      state.year = 2025;
    } else if (name === "share") {
      complete();
      state.screen = "share";
      state.kind = "month";
      state.shareReturn = "home";
      state.share.includeAmounts = false;
      state.share.includeCategories = true;
      state.share.includeBrand = false;
      state.share.theme = "paper";
    } else if (name === "hidden") {
      complete();
      state.screen = "home";
      state.kind = "month";
      state.hideAmounts = true;
    } else if (name === "incomplete") {
      complete();
      state.screen = "home";
      state.kind = "month";
      state.monthKey = "2026-12";
    } else if (name === "insufficient") {
      state.scenario = "sparse";
      state.screen = "home";
      state.kind = "month";
      state.monthKey = "2026-12";
      state.year = 2026;
      state.hideAmounts = false;
      state.detailTab = "changes";
      state.sheet = null;
    } else if (name === "empty") {
      state.scenario = "empty";
      state.screen = "home";
      state.kind = "month";
      state.monthKey = "2026-12";
      state.year = 2026;
      state.hideAmounts = false;
      state.detailTab = "changes";
      state.sheet = null;
    } else if (name === "unconverted") {
      complete();
      state.scenario = "unconverted";
      state.screen = "home";
      state.kind = "month";
    } else if (name === "english-large") {
      complete();
      state.screen = "detail";
      state.kind = "month";
      state.lang = "en";
      state.textSize = "large";
      state.theme = "light";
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
        state.screen = "entry-stats";
        state.entryOrigin = "entry-stats";
        state.sheet = null;
        commit({ focusHeading: true });
        break;
      case "tab-me":
        state.screen = "entry-me";
        state.entryOrigin = "entry-me";
        state.sheet = null;
        commit({ focusHeading: true });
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
      case "open-detail":
        state.screen = "detail";
        state.detailTab = "changes";
        state.sheet = null;
        commit({ focusHeading: true });
        break;
      case "open-share":
        state.shareReturn = state.screen === "detail" ? "detail" : "home";
        state.screen = "share";
        state.sheet = null;
        commit({ focusHeading: true });
        break;
      case "open-evidence":
        state.returnFocusKey = actionEl.getAttribute("data-focus-key");
        state.sheet = "evidence";
        commit();
        break;
      case "close-sheet":
        closeSheet();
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
      const kind = labButton.dataset.lab;
      const value = labButton.dataset.value;
      if (kind === "direction") state.direction = oneOf(value, VALID_DIRECTIONS, "a");
      if (kind === "theme") state.theme = oneOf(value, VALID_THEMES, "light");
      if (kind === "text") state.textSize = oneOf(value, VALID_TEXT, "normal");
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
    if (event.target.closest("[data-sheet-scrim]") && !event.target.closest(".sheet")) {
      closeSheet();
      return;
    }
    const actionEl = event.target.closest("[data-action]");
    if (!actionEl) return;
    if (actionEl.disabled) return;
    handleAction(actionEl);
  }

  function onDocumentChange(event) {
    const target = event.target;
    if (target === els.labScenario) {
      applyScenario(target.value);
      return;
    }
    if (target === els.labLanguage) {
      state.lang = oneOf(target.value, VALID_LANGS, "zh-Hans");
      commit();
      return;
    }
    const change = target.getAttribute("data-change");
    if (change === "kind") {
      state.kind = oneOf(target.value, VALID_KINDS, "month");
      state.detailTab = "changes";
      state.sheet = null;
      commit({ focusKey: target.getAttribute("data-focus-key") });
    } else if (change === "detail-tab") {
      state.detailTab = oneOf(target.value, VALID_DETAIL_TABS, "changes");
      commit({ focusKey: target.getAttribute("data-focus-key") });
    } else if (change === "share-option") {
      state.share[target.dataset.option] = !!target.checked;
      commit({ preserveScroll: true, focusKey: target.getAttribute("data-focus-key") });
    } else if (change === "share-theme") {
      state.share.theme = oneOf(target.value, VALID_SHARE_THEMES, "paper");
      commit({ preserveScroll: true, focusKey: target.getAttribute("data-focus-key") });
    }
  }

  function onDocumentKeydown(event) {
    if (event.key === "Escape" && state.sheet === "evidence") {
      event.preventDefault();
      closeSheet();
      return;
    }
    if (event.key !== "Tab" || state.sheet !== "evidence") return;
    const focusable = qsa('button:not([disabled]), [href], input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])', els.sheetRoot);
    if (!focusable.length) return;
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    if (event.shiftKey && (document.activeElement === first || !els.sheetRoot.contains(document.activeElement))) {
      event.preventDefault();
      last.focus();
    } else if (!event.shiftKey && (document.activeElement === last || !els.sheetRoot.contains(document.activeElement))) {
      event.preventDefault();
      first.focus();
    }
  }

  function bindEvents() {
    document.addEventListener("click", onDocumentClick);
    document.addEventListener("change", onDocumentChange);
    document.addEventListener("keydown", onDocumentKeydown);
  }

})();
