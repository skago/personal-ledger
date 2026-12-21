/*
 * Personal Ledger P4.0 — deterministic, local-only prototype data.
 *
 * This file is intentionally independent of the Swift app. Every number shown
 * in the prototype comes from these fictitious records and the functions
 * below. There is no network access, no analytics, and no real ledger data.
 *
 * Run in a browser as a classic script (window.P4Model) or with Node
 * (require("./model.js")) for consistency checks.
 */
(function (global) {
  "use strict";

  const AS_OF = "2026-12-21";
  const BASE_CURRENCY = "CNY";
  const SCENARIOS = ["complete", "unconverted", "sparse", "empty"];
  const CATEGORY_ORDER = ["housing", "food", "transport", "shopping", "leisure", "health", "bills"];
  const PERIOD_MIN_MONTH = "2024-01";
  const PERIOD_MAX_MONTH = "2026-12";
  const PERIOD_MIN_YEAR = 2024;
  const PERIOD_MAX_YEAR = 2026;

  const CATEGORY_META = {
    housing: { icon: "home", color: "#2C6E63" },
    food: { icon: "dining", color: "#D97A56" },
    transport: { icon: "transit", color: "#6F80A8" },
    shopping: { icon: "bag", color: "#B97592" },
    leisure: { icon: "book", color: "#A38A57" },
    health: { icon: "health", color: "#5B9470" },
    bills: { icon: "receipt", color: "#8C8580" }
  };

  // Amounts are in minor units (CNY cents). Dates are local calendar dates.
  const CATEGORY_AMOUNTS = {
    food: {
      2024: [1420, 1380, 1510, 1490, 1600, 1550, 1680, 1580, 1460, 1520, 1490, 1690],
      2025: [1500, 1460, 1580, 1560, 1750, 1700, 1820, 1670, 1540, 1630, 1980, 1760],
      2026: [1620, 1540, 1700, 1640, 1830, 1770, 1900, 1730, 1620, 1980, 1660, 980]
    },
    housing: {
      2024: [3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000],
      2025: [3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400],
      2026: [3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400]
    },
    transport: {
      2024: [560, 530, 600, 580, 620, 610, 680, 650, 570, 590, 560, 620],
      2025: [540, 520, 610, 590, 640, 620, 700, 660, 580, 600, 620, 570],
      2026: [790, 740, 800, 760, 820, 760, 700, 820, 760, 680, 610, 350]
    },
    shopping: {
      2024: [450, 620, 510, 800, 690, 580, 730, 650, 560, 610, 720, 1080],
      2025: [620, 540, 800, 710, 880, 760, 920, 850, 680, 770, 820, 1140],
      2026: [1000, 730, 840, 760, 920, 1100, 860, 920, 740, 810, 1350, 600]
    },
    leisure: {
      2024: [320, 280, 360, 420, 500, 450, 600, 520, 380, 400, 350, 540],
      2025: [350, 300, 420, 480, 560, 500, 680, 590, 420, 450, 390, 620],
      2026: [420, 360, 450, 520, 650, 580, 760, 640, 480, 510, 470, 180]
    },
    health: {
      2024: [260, 180, 310, 280, 300, 240, 360, 320, 270, 250, 290, 350],
      2025: [280, 200, 330, 300, 320, 260, 380, 340, 290, 270, 310, 370],
      2026: [320, 250, 380, 310, 350, 280, 420, 360, 300, 330, 460, 450]
    },
    bills: {
      2024: [380, 400, 410, 400, 430, 420, 450, 430, 390, 410, 390, 430],
      2025: [400, 420, 430, 420, 450, 440, 470, 450, 410, 430, 410, 450],
      2026: [430, 450, 460, 440, 480, 470, 500, 480, 440, 460, 450, 0]
    }
  };

  const INCOME_BY_YEAR = {
    2024: [18000, 18000, 18000, 22000, 18000, 18000, 18000, 18000, 18000, 18000, 18000, 18000],
    2025: [20000, 20000, 26000, 20000, 20000, 20000, 20000, 20000, 20000, 20000, 20000, 20000],
    2026: [20500, 28500, 20500, 20500, 20500, 20500, 20500, 20500, 20500, 20500, 20500, 20500]
  };

  const INCOME_COUNTS = {
    2024: [1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1],
    2025: [1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1],
    2026: [1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
  };

  const EXPENSE_COUNTS = {
    2024: [34, 36, 38, 40, 43, 41, 45, 43, 39, 41, 40, 46],
    2025: [42, 40, 45, 44, 49, 46, 51, 48, 43, 45, 47, 50],
    2026: [48, 44, 49, 47, 52, 50, 54, 51, 46, 49, 51, 28]
  };

  const RECORD_DAYS = {
    2024: [18, 17, 19, 20, 21, 19, 22, 21, 18, 19, 18, 21],
    2025: [20, 18, 22, 21, 25, 22, 23, 21, 19, 22, 20, 21],
    2026: [21, 19, 22, 20, 23, 21, 22, 21, 19, 21, 20, 14]
  };

  const MERCHANTS = {
    2024: [
      { key: "market", count: 51, amountMinor: 368000 },
      { key: "canteen", count: 48, amountMinor: 72000 },
      { key: "metro", count: 46, amountMinor: 91000 }
    ],
    2025: [
      { key: "metro", count: 68, amountMinor: 126000 },
      { key: "canteen", count: 57, amountMinor: 85500 },
      { key: "market", count: 43, amountMinor: 324000 }
    ],
    2026: [
      { key: "canteen", count: 62, amountMinor: 102000 },
      { key: "metro", count: 59, amountMinor: 110500 },
      { key: "market", count: 42, amountMinor: 318000 }
    ]
  };

  // Only visible in the explicit "unconverted" scenario. These rows are never
  // added to any base-currency total, share, average or percentage.
  const UNCONVERTED_ROWS = [
    { date: "2024-07-12", currency: "EUR", type: "expense", amountMinor: 2200, count: 1 },
    { date: "2025-03-15", currency: "USD", type: "expense", amountMinor: 1600, count: 1 },
    { date: "2025-04-10", currency: "JPY", type: "income", amountMinor: 120000, count: 1 },
    { date: "2025-09-20", currency: "USD", type: "expense", amountMinor: 2600, count: 1 },
    { date: "2026-02-10", currency: "GBP", type: "expense", amountMinor: 900, count: 1 },
    { date: "2026-11-06", currency: "USD", type: "expense", amountMinor: 1850, count: 1 },
    { date: "2026-11-18", currency: "USD", type: "expense", amountMinor: 650, count: 1 },
    { date: "2026-12-10", currency: "USD", type: "expense", amountMinor: 1200, count: 1 }
  ];

  const SPARSE = {
    kind: "sparse",
    ledgerEarliest: "2026-12-08",
    sparseMonth: "2026-12",
    expenseMinor: 6800,
    amount: 6800,
    category: "food",
    day: 8
  };

  function pad2(n) {
    return String(n).padStart(2, "0");
  }

  function makeMonthKey(year, month) {
    return year + "-" + pad2(month);
  }

  function parseMonthKey(key) {
    const parts = String(key).split("-").map(Number);
    return { year: parts[0], month: parts[1] };
  }

  function daysInMonth(year, month) {
    return new Date(Date.UTC(year, month, 0)).getUTCDate();
  }

  function periodRange(kind, key) {
    if (kind === "month") {
      const p = parseMonthKey(key);
      return {
        kind,
        key,
        year: p.year,
        month: p.month,
        start: makeMonthKey(p.year, p.month) + "-01",
        end: makeMonthKey(p.year, p.month) + "-" + pad2(daysInMonth(p.year, p.month))
      };
    }
    const year = Number(key);
    return {
      kind: "year",
      key: String(year),
      year,
      month: null,
      start: year + "-01-01",
      end: year + "-12-31"
    };
  }

  function shiftMonthKey(key, step) {
    const p = parseMonthKey(key);
    const index = p.year * 12 + (p.month - 1) + step;
    return Math.floor(index / 12) + "-" + pad2((index % 12) + 1);
  }

  function previousPeriodRange(kind, key) {
    if (kind === "month") {
      return periodRange("month", shiftMonthKey(key, -1));
    }
    return periodRange("year", String(Number(key) - 1));
  }

  function getDefaultSelection(scenario) {
    if (scenario === "sparse" || scenario === "empty") {
      return { month: "2026-12", year: 2026 };
    }
    return { month: "2026-11", year: 2025 };
  }

  function getAvailableYears(kind) {
    if (kind === "month") return null;
    return [PERIOD_MIN_YEAR, PERIOD_MAX_YEAR];
  }

  function monthData(dataset, year, month) {
    const empty = {
      incomeMinor: 0,
      incomeCount: 0,
      expenseByCategory: Object.fromEntries(CATEGORY_ORDER.map((k) => [k, 0])),
      expenseMinor: 0,
      expenseCount: 0,
      recordDays: 0,
      maxExpense: null
    };
    if (dataset.kind === "empty") return empty;

    if (dataset.kind === "sparse") {
      if (makeMonthKey(year, month) !== SPARSE.sparseMonth) return empty;
      return {
        incomeMinor: 0,
        incomeCount: 0,
        expenseByCategory: { housing: 0, food: SPARSE.expenseMinor, transport: 0, shopping: 0, leisure: 0, health: 0, bills: 0 },
        expenseMinor: SPARSE.expenseMinor,
        expenseCount: 1,
        recordDays: 1,
        maxExpense: { amountMinor: SPARSE.expenseMinor, category: "food", date: SPARSE.ledgerEarliest }
      };
    }

    if (year < 2024 || year > 2026) return empty;
    const i = month - 1;
    const byCategory = {};
    let expenseMinor = 0;
    for (const category of CATEGORY_ORDER) {
      // The fixture arrays are expressed in whole CNY for readability.
      // Ledger amounts are stored in minor units (CNY cents).
      const value = CATEGORY_AMOUNTS[category][year][i] * 100;
      byCategory[category] = value;
      expenseMinor += value;
    }
    const housingAmount = byCategory.housing;
    const maxExpense = housingAmount > 0
      ? {
          amountMinor: housingAmount,
          category: "housing",
          date: makeMonthKey(year, month) + "-02"
        }
      : null;
    return {
      incomeMinor: INCOME_BY_YEAR[year][i] * 100,
      incomeCount: INCOME_COUNTS[year][i],
      expenseByCategory: byCategory,
      expenseMinor,
      expenseCount: EXPENSE_COUNTS[year][i],
      recordDays: RECORD_DAYS[year][i],
      maxExpense
    };
  }

  function unconvertedRowsInRange(scenario, start, end) {
    if (scenario !== "unconverted") return [];
    return UNCONVERTED_ROWS.filter((row) => row.date >= start && row.date <= end);
  }

  function groupUnconverted(rows) {
    const grouped = new Map();
    for (const row of rows) {
      const key = row.currency + "|" + row.type;
      const current = grouped.get(key) || {
        currency: row.currency,
        type: row.type,
        amountMinor: 0,
        count: 0
      };
      current.amountMinor += row.amountMinor;
      current.count += row.count;
      grouped.set(key, current);
    }
    return Array.from(grouped.values()).sort((a, b) => {
      if (a.currency !== b.currency) return a.currency.localeCompare(b.currency);
      return a.type.localeCompare(b.type);
    });
  }

  function ledgerEarliestFor(scenario) {
    if (scenario === "empty") return null;
    if (scenario === "sparse") return SPARSE.ledgerEarliest;
    return "2024-01-01";
  }

  function datasetKindFor(scenario) {
    if (scenario === "sparse" || scenario === "empty") return scenario;
    return "base";
  }

  // Aggregate raw records for a date range. This is the only place base money
  // totals are calculated; all visible screens read these fields.
  function aggregateRange(scenario, range, asOf) {
    const effectiveEnd = range.end > asOf ? asOf : range.end;
    const datasetKind = datasetKindFor(scenario);
    const dataset = { kind: datasetKind, ledgerEarliest: ledgerEarliestFor(scenario) };
    const startMonth = parseMonthKey(range.start.slice(0, 7));
    const endMonth = parseMonthKey(range.end.slice(0, 7));

    let incomeMinor = 0;
    let expenseMinor = 0;
    let incomeCount = 0;
    let expenseCount = 0;
    let recordDays = 0;
    let maxExpense = null;
    const categories = Object.fromEntries(CATEGORY_ORDER.map((k) => [k, 0]));
    const monthly = [];

    let cursorYear = startMonth.year;
    let cursorMonth = startMonth.month;
    while (cursorYear < endMonth.year || (cursorYear === endMonth.year && cursorMonth <= endMonth.month)) {
      const monthKey = makeMonthKey(cursorYear, cursorMonth);
      const monthStart = monthKey + "-01";
      const monthEnd = monthKey + "-" + pad2(daysInMonth(cursorYear, cursorMonth));
      const isFuture = monthStart > effectiveEnd;

      if (isFuture) {
        monthly.push({ key: monthKey, year: cursorYear, month: cursorMonth, isFuture: true, hasAny: false, hasEligible: false, incomeMinor: 0, expenseMinor: 0, recordDays: 0 });
      } else {
        const md = monthData(dataset, cursorYear, cursorMonth);
        const visibleEnd = monthEnd > effectiveEnd ? effectiveEnd : monthEnd;
        const un = unconvertedRowsInRange(scenario, monthStart, visibleEnd);
        const included = md.incomeCount + md.expenseCount;
        const hasAny = included + un.reduce((sum, row) => sum + row.count, 0) > 0;
        monthly.push({
          key: monthKey,
          year: cursorYear,
          month: cursorMonth,
          isFuture: false,
          hasAny,
          hasEligible: included > 0,
          incomeMinor: md.incomeMinor,
          expenseMinor: md.expenseMinor,
          recordDays: md.recordDays
        });
        incomeMinor += md.incomeMinor;
        expenseMinor += md.expenseMinor;
        incomeCount += md.incomeCount;
        expenseCount += md.expenseCount;
        recordDays += md.recordDays;
        for (const category of CATEGORY_ORDER) categories[category] += md.expenseByCategory[category];
        if (md.maxExpense) {
          if (!maxExpense ||
              md.maxExpense.amountMinor > maxExpense.amountMinor ||
              (md.maxExpense.amountMinor === maxExpense.amountMinor && md.maxExpense.date < maxExpense.date)) {
            maxExpense = md.maxExpense;
          }
        }
      }

      cursorMonth += 1;
      if (cursorMonth > 12) {
        cursorMonth = 1;
        cursorYear += 1;
      }
    }

    const unconverted = groupUnconverted(unconvertedRowsInRange(scenario, range.start, effectiveEnd));
    const unconvertedCount = unconverted.reduce((sum, row) => sum + row.count, 0);
    const includedCount = incomeCount + expenseCount;

    return {
      range,
      effectiveEnd,
      isComplete: range.end <= asOf,
      incomeMinor,
      expenseMinor,
      incomeCount,
      expenseCount,
      includedCount,
      allRecordCount: includedCount + unconvertedCount,
      unconvertedCount,
      recordDays,
      categories,
      monthly,
      maxExpense,
      unconverted
    };
  }

  function percentChange(current, previous) {
    if (!(previous > 0)) return null;
    return ((current - previous) / previous) * 100;
  }

  function categoryChanges(current, previous) {
    const changes = [];
    for (const category of CATEGORY_ORDER) {
      const cur = current.categories[category] || 0;
      const prev = previous.categories[category] || 0;
      if (cur === 0 && prev === 0) continue;
      let kind = "increase";
      if (prev === 0 && cur > 0) kind = "new";
      else if (cur === 0 && prev > 0) kind = "notRecorded";
      else if (cur < prev) kind = "decrease";
      else if (cur === prev) kind = "same";
      changes.push({
        category,
        currentMinor: cur,
        previousMinor: prev,
        deltaMinor: cur - prev,
        percent: percentChange(cur, prev),
        kind
      });
    }
    return changes.sort((a, b) => {
      const diff = Math.abs(b.deltaMinor) - Math.abs(a.deltaMinor);
      if (diff !== 0) return diff;
      const order = CATEGORY_ORDER.indexOf(a.category) - CATEGORY_ORDER.indexOf(b.category);
      return order;
    });
  }

  function comparisonFor(scenario, kind, key, current, asOf) {
    const period = current.range;
    const reasons = [];
    if (!current.isComplete) return { comparison: null, reason: "periodIncomplete", reasons: ["periodIncomplete"] };
    if (current.includedCount === 0) return { comparison: null, reason: "currentNoEligible", reasons: ["currentNoEligible"] };

    const previous = aggregateRange(scenario, previousPeriodRange(kind, key), asOf);
    if (previous.includedCount === 0) return { comparison: null, reason: "previousNoRecords", reasons: ["previousNoRecords"] };

    const earliest = ledgerEarliestFor(scenario);
    if (!earliest || earliest > previous.range.start) {
      return { comparison: null, reason: "insufficientHistory", reasons: ["insufficientHistory"] };
    }

    const incomeDelta = current.incomeMinor - previous.incomeMinor;
    const expenseDelta = current.expenseMinor - previous.expenseMinor;
    const expenseCountDelta = current.expenseCount - previous.expenseCount;
    return {
      comparison: {
        previous: previous.range,
        previousIncomeMinor: previous.incomeMinor,
        previousExpenseMinor: previous.expenseMinor,
        previousIncludedCount: previous.includedCount,
        previousExpenseCount: previous.expenseCount,
        incomeDeltaMinor: incomeDelta,
        expenseDeltaMinor: expenseDelta,
        expenseCountDelta,
        incomePercent: percentChange(current.incomeMinor, previous.incomeMinor),
        expensePercent: percentChange(current.expenseMinor, previous.expenseMinor),
        incomeCountPercent: percentChange(current.incomeCount, previous.incomeCount),
        expenseCountPercent: percentChange(current.expenseCount, previous.expenseCount),
        categoryChanges: categoryChanges(current, previous),
        hasComparableExpense: previous.expenseMinor > 0,
        hasComparableIncome: previous.incomeMinor > 0,
        hasComparableExpenseCount: previous.expenseCount > 0
      },
      reason: null,
      reasons: []
    };
  }

  function findStreak(scenario, monthKey) {
    const candidates = [];
    for (const category of CATEGORY_ORDER) {
      const values = [];
      const months = [];
      for (let step = -3; step <= 0; step += 1) {
        const key = shiftMonthKey(monthKey, step);
        const p = parseMonthKey(key);
        if (p.year < 2024 || p.year > 2026) { values.length = 0; break; }
        const md = monthData({ kind: datasetKindFor(scenario), ledgerEarliest: ledgerEarliestFor(scenario) }, p.year, p.month);
        values.push(md.expenseByCategory[category]);
        months.push(key);
      }
      if (values.length !== 4 || values.some((value) => value <= 0)) continue;
      if (values[0] > values[1] && values[1] > values[2] && values[2] > values[3]) {
        candidates.push({ category, months, values, kind: "decrease" });
      }
      if (values[0] < values[1] && values[1] < values[2] && values[2] < values[3]) {
        candidates.push({ category, months, values, kind: "increase" });
      }
    }
    return candidates;
  }

  function buildInsights(scenario, kind, key, current, comparisonInfo) {
    const insights = [];
    const c = comparisonInfo.comparison;
    if (kind === "month" && c) {
      const decreases = c.categoryChanges.filter((row) => row.deltaMinor < 0).sort((a, b) => a.deltaMinor - b.deltaMinor);
      const increases = c.categoryChanges.filter((row) => row.deltaMinor > 0).sort((a, b) => b.deltaMinor - a.deltaMinor);
      if (decreases.length || increases.length) {
        insights.push({
          id: "month.change",
          kind: "change",
          topDecrease: decreases[0] || null,
          topIncrease: increases[0] || null,
          totalDeltaMinor: c.expenseDeltaMinor,
          totalPercent: c.expensePercent,
          previous: c.previous
        });
      }
    }
    if (current.expenseMinor > 0) {
      const top = Object.entries(current.categories).sort((a, b) => {
        if (b[1] !== a[1]) return b[1] - a[1];
        return CATEGORY_ORDER.indexOf(a[0]) - CATEGORY_ORDER.indexOf(b[0]);
      })[0];
      insights.push({
        id: "topCategory",
        kind: "structure",
        category: top[0],
        amountMinor: top[1],
        shareRaw: current.expenseMinor > 0 ? top[1] / current.expenseMinor : null
      });
    }
    if (kind === "month" && current.isComplete) {
      const streaks = findStreak(scenario, key);
      if (streaks.length) insights.push({ id: "streak", kind: "streak", entries: streaks });
      if (c && c.hasComparableExpenseCount) {
        insights.push({
          id: "frequency",
          kind: "frequency",
          currentCount: current.expenseCount,
          previousCount: c.previousExpenseCount,
          delta: c.expenseCountDelta,
          percent: c.expenseCountPercent
        });
      }
    }
    if (kind === "year" && c) {
      const increases = c.categoryChanges.filter((row) => row.deltaMinor > 0).sort((a, b) => b.deltaMinor - a.deltaMinor);
      const decreases = c.categoryChanges.filter((row) => row.deltaMinor < 0).sort((a, b) => a.deltaMinor - b.deltaMinor);
      if (increases.length || decreases.length) {
        insights.push({
          id: "year.change",
          kind: "change",
          topIncrease: increases[0] || null,
          topDecrease: decreases[0] || null,
          totalDeltaMinor: c.expenseDeltaMinor,
          totalPercent: c.expensePercent
        });
      }
    }
    if (kind === "year" && current.isComplete) {
      const expenses = current.monthly.filter((m) => !m.isFuture && m.hasEligible && m.expenseMinor > 0);
      if (expenses.length >= 2) {
        const sorted = expenses.slice().sort((a, b) => b.expenseMinor - a.expenseMinor || a.month - b.month);
        insights.push({
          id: "year.months",
          kind: "months",
          highest: sorted[0],
          lowest: sorted[sorted.length - 1]
        });
      }
      const withDays = current.monthly.filter((m) => !m.isFuture && m.hasAny && m.recordDays > 0);
      if (withDays.length) {
        const sorted = withDays.slice().sort((a, b) => b.recordDays - a.recordDays || a.month - b.month);
        insights.push({ id: "year.recordPeak", kind: "recordPeak", month: sorted[0] });
      }
    }
    if (kind === "year" && current.unconverted.length) {
      // The unconverted facts are displayed as a persistent disclosure, not as
      // a "finding". Keeping them out of insights prevents false comparisons.
    }
    return insights;
  }

  function snapshot(scenario, kind, key, options) {
    const opts = options || {};
    const asOf = opts.asOf || AS_OF;
    const range = periodRange(kind, key);
    const current = aggregateRange(scenario, range, asOf);
    const cmp = comparisonFor(scenario, kind, key, current, asOf);
    const insights = buildInsights(scenario, kind, key, current, cmp);
    const state = current.allRecordCount === 0
      ? "empty"
      : current.includedCount === 0
        ? "unconvertedOnly"
        : current.allRecordCount === 1
          ? "single"
          : "ready";

    return {
      scenario,
      kind,
      key: String(key),
      period: range,
      asOf,
      baseCurrency: BASE_CURRENCY,
      isComplete: current.isComplete,
      effectiveEnd: current.effectiveEnd,
      ledgerEarliest: ledgerEarliestFor(scenario),
      state,
      totals: {
        incomeMinor: current.incomeMinor,
        expenseMinor: current.expenseMinor,
        netMinor: current.incomeMinor - current.expenseMinor,
        includedCount: current.includedCount,
        allRecordCount: current.allRecordCount,
        unconvertedCount: current.unconvertedCount,
        incomeCount: current.incomeCount,
        expenseCount: current.expenseCount
      },
      recordDayCount: current.recordDays,
      categories: CATEGORY_ORDER.map((category) => ({
        id: category,
        amountMinor: current.categories[category],
        shareRaw: current.expenseMinor > 0 ? current.categories[category] / current.expenseMinor : null
      })).filter((row) => row.amountMinor > 0).sort((a, b) => b.amountMinor - a.amountMinor),
      monthly: current.monthly,
      maxExpense: current.maxExpense,
      unconverted: current.unconverted,
      merchants: kind === "year" && MERCHANTS[range.year] ? MERCHANTS[range.year].slice(0, 3) : [],
      comparison: cmp.comparison,
      comparisonReason: cmp.reason,
      comparisonReasons: cmp.reasons,
      insights
    };
  }

  function getScenarioOptions() {
    return SCENARIOS.slice();
  }

  global.P4Model = {
    AS_OF,
    BASE_CURRENCY,
    CATEGORY_ORDER,
    CATEGORY_META,
    PERIOD_MIN_MONTH,
    PERIOD_MAX_MONTH,
    PERIOD_MIN_YEAR,
    PERIOD_MAX_YEAR,
    SCENARIOS,
    makeMonthKey,
    parseMonthKey,
    daysInMonth,
    periodRange,
    shiftMonthKey,
    previousPeriodRange,
    getDefaultSelection,
    monthData,
    aggregateRange,
    snapshot,
    findStreak,
    getScenarioOptions
  };

  if (typeof module !== "undefined" && module.exports) {
    module.exports = global.P4Model;
  }
})(typeof window !== "undefined" ? window : globalThis);
