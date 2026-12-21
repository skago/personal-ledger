/*
 * Personal Ledger P4.0.1 — deterministic, local-only prototype data.
 *
 * The source of truth is a deterministic transaction list. Every report total,
 * insight, count and bill-list figure is derived from that same list.
 * No network, no real ledger data, no persistence.
 *
 * Run in a browser as a classic script (window.P4Model) or with Node
 * (require("./model.js")) for the saved data checks.
 */
(function (global) {
  "use strict";

  const AS_OF = "2026-12-21";
  const BASE_CURRENCY = "CNY";
  const SCENARIOS = ["complete", "unconverted", "unconvertedOnly", "sparse", "empty"];
  const CATEGORY_ORDER = ["housing", "food", "transport", "shopping", "leisure", "health", "bills"];
  const PERIOD_MIN_MONTH = "2024-01";
  const PERIOD_MAX_MONTH = "2026-12";
  const PERIOD_MIN_YEAR = 2024;
  const PERIOD_MAX_YEAR = 2026;
  // Editorial product rule, not a statistical-significance test. If neither the
  // total nor any single category moves by at least ¥10.00, the main insight is
  // deliberately "no reportable change" instead of a coin-level headline.
  const REPORTABLE_EPSILON_MINOR = 1000;
  const DEFAULT_SHARE_OPTIONS = Object.freeze({ includeAmounts: false, includeCategories: false, includeBrand: false });

  const CATEGORY_TREE = {
    housing: {
      icon: "home", color: "#2C6E63",
      leaves: [{ id: "housing-rent", merchants: ["landlord"] }]
    },
    food: {
      icon: "dining", color: "#D97A56",
      leaves: [
        { id: "food-dining", merchants: ["canteen", "bistro", "cafe"] },
        { id: "food-groceries", merchants: ["market"] }
      ]
    },
    transport: {
      icon: "transit", color: "#6F80A8",
      leaves: [
        { id: "transport-public", merchants: ["metro", "bus"] },
        { id: "transport-taxi", merchants: ["taxi"] }
      ]
    },
    shopping: {
      icon: "bag", color: "#B97592",
      leaves: [
        { id: "shopping-daily", merchants: ["daily", "pharmacy"] },
        { id: "shopping-digital", merchants: ["electronics"] }
      ]
    },
    leisure: {
      icon: "book", color: "#A38A57",
      leaves: [
        { id: "leisure-out", merchants: ["cinema"] },
        { id: "leisure-subscriptions", merchants: ["streaming"] }
      ]
    },
    health: {
      icon: "health", color: "#5B9470",
      leaves: [{ id: "health-care", merchants: ["clinic"] }]
    },
    bills: {
      icon: "receipt", color: "#8C8580",
      leaves: [{ id: "bills-utilities", merchants: ["utilities", "mobile"] }]
    }
  };

  const CATEGORY_META = {};
  CATEGORY_ORDER.forEach(function (id) {
    CATEGORY_META[id] = {
      icon: CATEGORY_TREE[id].icon,
      color: CATEGORY_TREE[id].color,
      leaves: CATEGORY_TREE[id].leaves.map(function (leaf) { return leaf.id; })
    };
  });
  const LEAF_TO_ROOT = {};
  CATEGORY_ORDER.forEach(function (rootId) {
    CATEGORY_TREE[rootId].leaves.forEach(function (leaf) { LEAF_TO_ROOT[leaf.id] = rootId; });
  });
  LEAF_TO_ROOT["income-salary"] = "income-salary";

  // Whole CNY for readability; converted to cents when transactions are built.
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
    2024: [34, 36, 38, 40, 43, 39, 45, 43, 39, 41, 40, 46],
    2025: [42, 40, 45, 44, 49, 46, 51, 48, 43, 45, 47, 50],
    2026: [48, 44, 49, 47, 52, 50, 54, 51, 46, 49, 51, 28]
  };
  const RECORD_DAYS = {
    2024: [18, 17, 19, 20, 21, 19, 22, 21, 18, 19, 18, 21],
    2025: [20, 18, 22, 21, 25, 22, 23, 21, 19, 22, 20, 21],
    2026: [21, 19, 22, 20, 23, 21, 22, 21, 19, 21, 20, 14]
  };

  // These dates are deliberately already part of the selected record-day set,
  // so the optional unconverted rows do not silently change "days with records".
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
  const SPARSE_MONTH = "2026-12";
  const SPARSE_AMOUNT = 6800;
  const SPARSE_DATE = "2026-12-08";

  const CACHE = {};

  function pad2(n) { return String(n).padStart(2, "0"); }
  function makeMonthKey(year, month) { return year + "-" + pad2(month); }
  function parseMonthKey(key) {
    const p = String(key).split("-").map(Number);
    return { year: p[0], month: p[1] };
  }
  function daysInMonth(year, month) { return new Date(Date.UTC(year, month, 0)).getUTCDate(); }
  function periodRange(kind, key) {
    if (kind === "month") {
      const p = parseMonthKey(key);
      return { kind, key, year: p.year, month: p.month, start: makeMonthKey(p.year, p.month) + "-01", end: makeMonthKey(p.year, p.month) + "-" + pad2(daysInMonth(p.year, p.month)) };
    }
    const year = Number(key);
    return { kind: "year", key: String(year), year, month: null, start: year + "-01-01", end: year + "-12-31" };
  }
  function shiftMonthKey(key, step) {
    const p = parseMonthKey(key);
    const index = p.year * 12 + (p.month - 1) + step;
    return Math.floor(index / 12) + "-" + pad2((index % 12) + 1);
  }
  function previousPeriodRange(kind, key) {
    return kind === "month" ? periodRange("month", shiftMonthKey(key, -1)) : periodRange("year", String(Number(key) - 1));
  }
  function getDefaultSelection(scenario) {
    // Product default: latest complete natural month / year. The sparse fixture
    // is the one deliberate QA exception: its source month is 2026-12 so the
    // single-record boundary state can be opened directly.
    if (scenario === "sparse") return { month: SPARSE_MONTH, year: 2025 };
    return { month: "2026-11", year: 2025 };
  }
  function isValidMonthKey(value) {
    if (typeof value !== "string" || !/^\d{4}-\d{2}$/.test(value)) return false;
    const p = parseMonthKey(value);
    return p.month >= 1 && p.month <= 12 && value >= PERIOD_MIN_MONTH && value <= PERIOD_MAX_MONTH;
  }
  function validYear(value) {
    const n = Number(value);
    return Number.isInteger(n) && n >= PERIOD_MIN_YEAR && n <= PERIOD_MAX_YEAR;
  }

  function hash32(text) {
    let h = 2166136261;
    for (let i = 0; i < text.length; i += 1) {
      h ^= text.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return h >>> 0;
  }

  function allocateCounts(totalCount, roots) {
    const active = roots.filter(function (row) { return row.amountMinor > 0; });
    const counts = {};
    active.forEach(function (row) { counts[row.id] = 1; });
    let remaining = totalCount - active.length;
    if (remaining < 0) throw new Error("Counts below one-per-active-category");
    const recipients = active.filter(function (row) { return row.id !== "housing"; });
    const pool = recipients.length ? recipients : active;
    const poolTotal = pool.reduce(function (sum, row) { return sum + row.amountMinor; }, 0);
    if (remaining > 0) {
      const exact = pool.map(function (row) { return (row.amountMinor / poolTotal) * remaining; });
      const extra = exact.map(function (value) { return Math.floor(value); });
      let leftover = remaining - extra.reduce(function (sum, value) { return sum + value; }, 0);
      const order = exact.map(function (value, index) { return { index, frac: value - extra[index] }; })
        .sort(function (a, b) { return b.frac - a.frac || a.index - b.index; });
      for (let i = 0; leftover > 0; i += 1) {
        extra[order[i % order.length].index] += 1;
        leftover -= 1;
      }
      pool.forEach(function (row, index) { counts[row.id] += extra[index]; });
    }
    return counts;
  }

  function splitAmount(total, count, seed) {
    if (count === 1) return [total];
    if (count <= 0) return [];
    const weights = [];
    let weightSum = 0;
    for (let i = 0; i < count; i += 1) {
      const w = 1 + (hash32(seed + ":" + i) % 6);
      weights.push(w);
      weightSum += w;
    }
    const exact = weights.map(function (w) { return (total * w) / weightSum; });
    const parts = exact.map(function (value) { return Math.floor(value); });
    let remainder = total - parts.reduce(function (sum, value) { return sum + value; }, 0);
    const order = exact.map(function (value, index) { return { index, frac: value - parts[index] }; })
      .sort(function (a, b) { return b.frac - a.frac || a.index - b.index; });
    for (let i = 0; remainder > 0; i += 1) {
      parts[order[i % order.length].index] += 1;
      remainder -= 1;
    }
    return parts;
  }

  function leafFor(rootId, index, seed) {
    const leaves = CATEGORY_TREE[rootId].leaves;
    if (leaves.length === 1) return leaves[0].id;
    // Alternating with a deterministic offset makes both children visible while
    // the root aggregate still equals the sum of its children.
    return leaves[(index + (hash32(seed) % leaves.length)) % leaves.length].id;
  }

  function chosenDays(year, month, count, maxDay) {
    const days = new Set([2]);
    const special = UNCONVERTED_ROWS
      .filter(function (row) { return row.date.slice(0, 7) === makeMonthKey(year, month); })
      .map(function (row) { return Number(row.date.slice(8, 10)); });
    special.forEach(function (day) { days.add(day); });
    const seed = makeMonthKey(year, month) + "|days";
    let cursor = 1;
    while (days.size < count) {
      const candidate = 1 + (hash32(seed + ":" + cursor) % maxDay);
      days.add(candidate);
      cursor += 1;
    }
    return Array.from(days).sort(function (a, b) { return a - b; });
  }

  function assertSum(list, total, label) {
    const sum = list.reduce(function (acc, value) { return acc + value; }, 0);
    if (sum !== total) throw new Error(label + " mismatch: " + sum + " !== " + total);
  }

  function buildBaseTransactions() {
    const tx = [];
    let sequence = 0;
    for (let year = 2024; year <= 2026; year += 1) {
      for (let month = 1; month <= 12; month += 1) {
        const monthKey = makeMonthKey(year, month);
        const incomplete = year === 2026 && month === 12;
        const maxDay = incomplete ? 21 : daysInMonth(year, month);
        const roots = CATEGORY_ORDER.map(function (id) {
          return { id, amountMinor: CATEGORY_AMOUNTS[id][year][month - 1] * 100 };
        });
        const totalExpense = roots.reduce(function (sum, row) { return sum + row.amountMinor; }, 0);
        const totalExpenseCount = EXPENSE_COUNTS[year][month - 1];
        const counts = allocateCounts(totalExpenseCount, roots);
        const days = chosenDays(year, month, RECORD_DAYS[year][month - 1], maxDay);
        const monthTx = [];

        roots.forEach(function (root) {
          const rootId = root.id;
          const count = counts[rootId];
          const amounts = splitAmount(root.amountMinor, count, monthKey + "|" + rootId + "|amounts");
          assertSum(amounts, root.amountMinor, monthKey + "/" + rootId);
          amounts.forEach(function (amountMinor, index) {
            const seed = monthKey + "|" + rootId + "|" + index;
            const leaf = rootId === "housing" ? "housing-rent" : leafFor(rootId, index, seed);
            const merchants = (CATEGORY_TREE[rootId].leaves.find(function (item) { return item.id === leaf; }) || { merchants: ["example"] }).merchants;
            const merchantKey = rootId === "housing" ? "landlord" : merchants[hash32(seed + "|merchant") % merchants.length];
            monthTx.push({
              id: "tx-" + pad2(year) + pad2(month) + "-" + String(sequence++).padStart(4, "0"),
              type: "expense",
              amountMinor,
              originalCurrency: BASE_CURRENCY,
              baseCurrency: BASE_CURRENCY,
              baseAmountMinor: amountMinor,
              conversionStatus: "converted",
              categoryId: leaf,
              rootCategoryId: rootId,
              merchantKey,
              transactionDate: monthKey + "-02",
              seed
            });
          });
        });

        const incomeTotal = INCOME_BY_YEAR[year][month - 1] * 100;
        const incomeCount = INCOME_COUNTS[year][month - 1];
        const incomeAmounts = splitAmount(incomeTotal, incomeCount, monthKey + "|income");
        assertSum(incomeAmounts, incomeTotal, monthKey + "/income");
        incomeAmounts.forEach(function (amountMinor, index) {
          monthTx.push({
            id: "tx-inc-" + pad2(year) + pad2(month) + "-" + String(sequence++).padStart(4, "0"),
            type: "income",
            amountMinor,
            originalCurrency: BASE_CURRENCY,
            baseCurrency: BASE_CURRENCY,
            baseAmountMinor: amountMinor,
            conversionStatus: "converted",
            categoryId: index === 0 ? "income-salary" : "income-salary",
            rootCategoryId: "income-salary",
            merchantKey: "salary",
            transactionDate: monthKey + "-01",
            seed: monthKey + "|income|" + index
          });
        });

        // Put the one housing payment on day 2. Other transactions cycle over the
        // chosen day set, guaranteeing every chosen date is actually used.
        const rest = monthTx.filter(function (row) { return row.rootCategoryId !== "housing"; });
        const housing = monthTx.filter(function (row) { return row.rootCategoryId === "housing"; });
        if (housing.length !== 1) throw new Error("Housing must have one payment: " + monthKey);
        housing[0].transactionDate = monthKey + "-02";
        rest.forEach(function (row, index) {
          row.transactionDate = monthKey + "-" + pad2(days[index % days.length]);
        });
        // Sort the generated row list by date for deterministic first occurrence.
        monthTx.sort(function (a, b) { return a.transactionDate.localeCompare(b.transactionDate) || a.id.localeCompare(b.id); });
        monthTx.forEach(function (row) { delete row.seed; });
        tx.push.apply(tx, monthTx);
      }
    }
    return tx;
  }

  function buildUnconvertedTransactions(rows) {
    return rows.map(function (row, index) {
      return {
        id: "tx-unconverted-" + index,
        type: row.type,
        amountMinor: row.amountMinor,
        originalCurrency: row.currency,
        baseCurrency: null,
        baseAmountMinor: null,
        conversionStatus: "unconverted",
        categoryId: null,
        rootCategoryId: null,
        merchantKey: null,
        transactionDate: row.date,
        count: row.count
      };
    });
  }

  function buildScenario(scenario) {
    if (CACHE[scenario]) return CACHE[scenario];
    let tx = [];
    let unconvertedRows = [];
    let ledgerEarliest = null;
    if (scenario === "empty") {
      tx = [];
    } else if (scenario === "sparse") {
      tx = [{
        id: "tx-sparse-1",
        type: "expense",
        amountMinor: SPARSE_AMOUNT,
        originalCurrency: BASE_CURRENCY,
        baseCurrency: BASE_CURRENCY,
        baseAmountMinor: SPARSE_AMOUNT,
        conversionStatus: "converted",
        categoryId: "food-dining",
        rootCategoryId: "food",
        merchantKey: "bistro",
        transactionDate: SPARSE_DATE
      }];
    } else if (scenario === "unconvertedOnly") {
      unconvertedRows = UNCONVERTED_ROWS.filter(function (row) { return row.date.slice(0, 7) === "2026-11"; });
    } else {
      tx = buildBaseTransactions();
      if (scenario === "unconverted") unconvertedRows = UNCONVERTED_ROWS;
    }
    const unconverted = buildUnconvertedTransactions(unconvertedRows);
    const all = tx.concat(unconverted);
    if (all.length) ledgerEarliest = all.map(function (row) { return row.transactionDate; }).sort()[0];
    const data = { transactions: all, ledgerEarliest };
    CACHE[scenario] = data;
    return data;
  }

  function allTransactions(scenario) {
    return buildScenario(scenario).transactions.slice();
  }

  function isEligible(tx) {
    return tx.conversionStatus !== "unconverted";
  }

  function inRange(tx, start, end) {
    return tx.transactionDate >= start && tx.transactionDate <= end;
  }

  function aggregate(scenario, range, asOf) {
    const dataset = buildScenario(scenario);
    const effectiveEnd = range.end > asOf ? asOf : range.end;
    const rows = dataset.transactions.filter(function (tx) { return inRange(tx, range.start, effectiveEnd); });
    const eligible = rows.filter(isEligible);
    const expenses = eligible.filter(function (tx) { return tx.type === "expense"; });
    const incomes = eligible.filter(function (tx) { return tx.type === "income"; });
    const unconverted = rows.filter(function (tx) { return !isEligible(tx); });
    const cats = {};
    CATEGORY_ORDER.forEach(function (id) { cats[id] = { amountMinor: 0, count: 0 }; });
    expenses.forEach(function (tx) {
      if (!cats[tx.rootCategoryId]) return;
      cats[tx.rootCategoryId].amountMinor += tx.amountMinor;
      cats[tx.rootCategoryId].count += 1;
    });
    const expenseMinor = expenses.reduce(function (sum, tx) { return sum + tx.baseAmountMinor; }, 0);
    const incomeMinor = incomes.reduce(function (sum, tx) { return sum + tx.baseAmountMinor; }, 0);
    const allRecordCount = rows.reduce(function (sum, tx) { return sum + (tx.count || 1); }, 0);
    const includedCount = eligible.length;
    const recordDaysAll = new Set(rows.map(function (tx) { return tx.transactionDate; })).size;
    const recordDaysIncluded = new Set(eligible.map(function (tx) { return tx.transactionDate; })).size;
    let maxExpense = null;
    expenses.forEach(function (tx) {
      if (!maxExpense || tx.baseAmountMinor > maxExpense.baseAmountMinor ||
          (tx.baseAmountMinor === maxExpense.baseAmountMinor && (tx.transactionDate < maxExpense.transactionDate ||
            (tx.transactionDate === maxExpense.transactionDate && tx.id < maxExpense.id)))) {
        maxExpense = tx;
      }
    });
    return {
      range,
      effectiveEnd,
      isComplete: range.end <= asOf,
      rows,
      eligible,
      expenses,
      incomes,
      unconverted,
      cats,
      totals: {
        incomeMinor,
        expenseMinor,
        netMinor: incomeMinor - expenseMinor,
        allRecordCount,
        includedRecordCount: includedCount,
        expenseCount: expenses.length,
        incomeCount: incomes.length,
        unconvertedCount: unconverted.reduce(function (sum, tx) { return sum + (tx.count || 1); }, 0)
      },
      recordDayCount: recordDaysAll,
      includedRecordDayCount: recordDaysIncluded,
      maxExpense
    };
  }

  function groupUnconverted(rows) {
    const map = new Map();
    rows.forEach(function (row) {
      const key = row.originalCurrency + "|" + row.type;
      const group = map.get(key) || { currency: row.originalCurrency, type: row.type, amountMinor: 0, count: 0 };
      group.amountMinor += row.amountMinor;
      group.count += row.count || 1;
      map.set(key, group);
    });
    return Array.from(map.values()).sort(function (a, b) { return a.currency.localeCompare(b.currency) || a.type.localeCompare(b.type); });
  }

  function pcChange(current, previous) {
    // A percentage is meaningful only when both periods have an included value.
    // Zero/"no records" must not turn into +∞% or −100%.
    if (!(previous > 0) || !(current > 0)) return null;
    return ((current - previous) / previous) * 100;
  }

  function categoryChanges(current, previous) {
    const rows = [];
    CATEGORY_ORDER.forEach(function (id) {
      const cur = current.cats[id];
      const prev = previous.cats[id];
      if (cur.amountMinor === 0 && prev.amountMinor === 0) return;
      let kind = "same";
      if (cur.amountMinor > prev.amountMinor) kind = prev.amountMinor === 0 ? "new" : "increase";
      else if (cur.amountMinor < prev.amountMinor) kind = cur.amountMinor === 0 ? "notRecorded" : "decrease";
      rows.push({
        categoryId: id,
        currentMinor: cur.amountMinor,
        previousMinor: prev.amountMinor,
        deltaMinor: cur.amountMinor - prev.amountMinor,
        percent: pcChange(cur.amountMinor, prev.amountMinor),
        currentCount: cur.count,
        previousCount: prev.count,
        kind
      });
    });
    return rows.sort(function (a, b) {
      const d = Math.abs(b.deltaMinor) - Math.abs(a.deltaMinor);
      return d !== 0 ? d : CATEGORY_ORDER.indexOf(a.categoryId) - CATEGORY_ORDER.indexOf(b.categoryId);
    });
  }

  function comparisonFor(scenario, kind, key, current, asOf) {
    if (!current.isComplete) return { comparison: null, reason: "periodIncomplete" };
    if (current.totals.includedRecordCount === 0) return { comparison: null, reason: "currentNoEligible" };
    const previous = aggregate(scenario, previousPeriodRange(kind, key), asOf);
    if (previous.totals.includedRecordCount === 0) return { comparison: null, reason: "previousNoRecords" };
    const earliest = buildScenario(scenario).ledgerEarliest;
    if (!earliest || earliest > previous.range.start) return { comparison: null, reason: "insufficientHistory" };
    const c = {
      previousRange: previous.range,
      previousExpenseMinor: previous.totals.expenseMinor,
      previousIncomeMinor: previous.totals.incomeMinor,
      previousExpenseCount: previous.totals.expenseCount,
      previousIncomeCount: previous.totals.incomeCount,
      previousIncludedCount: previous.totals.includedRecordCount,
      previousUnconvertedCount: previous.totals.unconvertedCount,
      currentExpenseMinor: current.totals.expenseMinor,
      currentExpenseCount: current.totals.expenseCount,
      expenseDeltaMinor: current.totals.expenseMinor - previous.totals.expenseMinor,
      expensePercent: pcChange(current.totals.expenseMinor, previous.totals.expenseMinor),
      incomeDeltaMinor: current.totals.incomeMinor - previous.totals.incomeMinor,
      expenseCountDelta: current.totals.expenseCount - previous.totals.expenseCount,
      incomeCountDelta: current.totals.incomeCount - previous.totals.incomeCount,
      categoryChanges: categoryChanges(current, previous)
    };
    return { comparison: c, reason: null };
  }

  function categoryRows(current) {
    return CATEGORY_ORDER.map(function (id) {
      return {
        id,
        amountMinor: current.cats[id].amountMinor,
        count: current.cats[id].count,
        shareRaw: current.totals.expenseMinor > 0 ? current.cats[id].amountMinor / current.totals.expenseMinor : null
      };
    }).filter(function (row) { return row.amountMinor > 0; }).sort(function (a, b) {
      return b.amountMinor - a.amountMinor || CATEGORY_ORDER.indexOf(a.id) - CATEGORY_ORDER.indexOf(b.id);
    });
  }

  function buildPrimaryInsight(snapshot) {
    if (snapshot.state === "empty") return { type: "change", status: "unavailable", reason: "noRecords" };
    if (snapshot.state === "unconvertedOnly") return { type: "change", status: "unavailable", reason: "noEligibleRecords" };
    if (!snapshot.isComplete) return { type: "change", status: "unavailable", reason: "periodIncomplete" };
    if (snapshot.state === "single") return { type: "change", status: "unavailable", reason: "insufficientData" };
    if (!snapshot.comparison) return { type: "change", status: "unavailable", reason: snapshot.comparisonReason || "noComparison" };
    const c = snapshot.comparison;
    const delta = c.expenseDeltaMinor;
    const changes = c.categoryChanges;
    const maxAbs = changes.reduce(function (m, row) { return Math.max(m, Math.abs(row.deltaMinor)); }, 0);
    const structural = maxAbs >= REPORTABLE_EPSILON_MINOR;
    const totalChange = Math.abs(delta) >= REPORTABLE_EPSILON_MINOR;

    if (c.currentExpenseMinor === 0 && c.previousExpenseMinor === 0) {
      return { type: "change", status: "unavailable", reason: "noExpense" };
    }
    if (c.previousExpenseMinor === 0 && c.currentExpenseMinor > 0) {
      return {
        type: "change", status: "previousZero", direction: "increase", total: {
          currentMinor: c.currentExpenseMinor, previousMinor: 0, deltaMinor: c.currentExpenseMinor, percent: null
        }, categoryChanges: changes, mainSourceIds: changes.filter(function (row) { return row.currentMinor > 0; }).slice(0, 1).map(function (row) { return row.categoryId; }), offsetIds: [], otherNetMinor: 0
      };
    }
    if (c.currentExpenseMinor === 0 && c.previousExpenseMinor > 0) {
      return { type: "change", status: "unavailable", reason: "noExpense" };
    }
    if (!totalChange && !structural) {
      return { type: "change", status: "noReportableChange", total: { currentMinor: c.currentExpenseMinor, previousMinor: c.previousExpenseMinor, deltaMinor: delta, percent: c.expensePercent }, categoryChanges: changes };
    }
    const direction = Math.abs(delta) < REPORTABLE_EPSILON_MINOR ? "flat" : (delta > 0 ? "increase" : "decrease");
    let mainSourceIds;
    if (direction === "increase") {
      const top = Math.max.apply(null, changes.map(function (row) { return row.deltaMinor; }));
      mainSourceIds = changes.filter(function (row) { return row.deltaMinor === top && top > 0; }).map(function (row) { return row.categoryId; });
    } else if (direction === "decrease") {
      const low = Math.min.apply(null, changes.map(function (row) { return row.deltaMinor; }));
      mainSourceIds = changes.filter(function (row) { return row.deltaMinor === low && low < 0; }).map(function (row) { return row.categoryId; });
    } else {
      mainSourceIds = changes.filter(function (row) { return Math.abs(row.deltaMinor) === maxAbs; }).map(function (row) { return row.categoryId; });
    }
    let offsetIds = [];
    if (direction === "increase") {
      const negative = changes.filter(function (row) { return row.deltaMinor < 0; });
      if (negative.length) offsetIds = [negative.sort(function (a, b) { return a.deltaMinor - b.deltaMinor; })[0].categoryId];
    } else if (direction === "decrease") {
      const positive = changes.filter(function (row) { return row.deltaMinor > 0; });
      if (positive.length) offsetIds = [positive.sort(function (a, b) { return b.deltaMinor - a.deltaMinor; })[0].categoryId];
    }
    const mainDelta = changes.filter(function (row) { return mainSourceIds.indexOf(row.categoryId) !== -1; }).reduce(function (sum, row) { return sum + row.deltaMinor; }, 0);
    const offsetDelta = changes.filter(function (row) { return offsetIds.indexOf(row.categoryId) !== -1; }).reduce(function (sum, row) { return sum + row.deltaMinor; }, 0);
    const otherNetMinor = delta - mainDelta - offsetDelta;
    return {
      type: "change",
      status: "reported",
      direction,
      structural,
      total: { currentMinor: c.currentExpenseMinor, previousMinor: c.previousExpenseMinor, deltaMinor: delta, percent: c.expensePercent },
      categoryChanges: changes,
      mainSourceIds,
      offsetIds,
      otherNetMinor,
      tiesMain: mainSourceIds.length > 1
    };
  }

  function monthCategoryAggregate(scenario, monthKey) {
    const p = parseMonthKey(monthKey);
    const range = periodRange("month", monthKey);
    const agg = aggregate(scenario, range, AS_OF);
    const result = {};
    CATEGORY_ORDER.forEach(function (id) { result[id] = agg.cats[id]; });
    return { perCategory: result, includedCount: agg.totals.includedRecordCount, recordDayCount: agg.recordDayCount, isComplete: agg.isComplete };
  }

  function strictFourMonthStreak(monthKeys, values, counts) {
    if (!Array.isArray(monthKeys) || !Array.isArray(values) || !Array.isArray(counts)) return null;
    if (monthKeys.length !== 4 || values.length !== 4 || counts.length !== 4) return null;
    for (let i = 1; i < 4; i += 1) {
      if (shiftMonthKey(monthKeys[i - 1], 1) !== monthKeys[i]) return null;
    }
    if (values.some(function (v) { return v <= 0; }) || counts.some(function (c) { return c <= 0; })) return null;
    const down = values[0] > values[1] && values[1] > values[2] && values[2] > values[3];
    const up = values[0] < values[1] && values[1] < values[2] && values[2] < values[3];
    if (!down && !up) return null;
    return { direction: down ? "decrease" : "increase" };
  }

  function findStreak(scenario, monthKey) {
    const p = parseMonthKey(monthKey);
    const end = periodRange("month", monthKey);
    if (end.end > AS_OF) return { status: "unavailable", reason: "periodIncomplete" };
    const candidates = [];
    CATEGORY_ORDER.forEach(function (categoryId) {
      const months = [];
      const values = [];
      const counts = [];
      for (let i = 3; i >= 0; i -= 1) {
        const key = shiftMonthKey(monthKey, -i);
        const r = periodRange("month", key);
        if (key < PERIOD_MIN_MONTH || key > PERIOD_MAX_MONTH || r.end > AS_OF) continue;
        const agg = aggregate(scenario, r, AS_OF);
        months.push(key);
        values.push(agg.cats[categoryId].amountMinor);
        counts.push(agg.cats[categoryId].count);
      }
      const result = strictFourMonthStreak(months, values, counts);
      if (result) {
        candidates.push({
          categoryId, months, values, counts,
          direction: result.direction,
          changes: 3,
          totalChangeMinor: values[3] - values[0]
        });
      }
    });
    if (!candidates.length) return { status: "none" };
    candidates.sort(function (a, b) {
      return Math.abs(b.totalChangeMinor) - Math.abs(a.totalChangeMinor) || CATEGORY_ORDER.indexOf(a.categoryId) - CATEGORY_ORDER.indexOf(b.categoryId);
    });
    return Object.assign({ status: "reported" }, candidates[0]);
  }

  function snapshot(scenario, kind, key, options) {
    const opts = options || {};
    const asOf = opts.asOf || AS_OF;
    const range = periodRange(kind, key);
    const current = aggregate(scenario, range, asOf);
    const cmp = comparisonFor(scenario, kind, key, current, asOf);
    const state = current.totals.allRecordCount === 0
      ? "empty"
      : current.totals.includedRecordCount === 0
        ? "unconvertedOnly"
        : current.totals.allRecordCount === 1 ? "single" : "ready";
    const snap = {
      scenario,
      kind,
      key: String(key),
      period: range,
      asOf,
      baseCurrency: BASE_CURRENCY,
      isComplete: current.isComplete,
      effectiveEnd: current.effectiveEnd,
      ledgerEarliest: buildScenario(scenario).ledgerEarliest,
      state,
      totals: current.totals,
      recordDayCount: current.recordDayCount,
      includedRecordDayCount: current.includedRecordDayCount,
      categories: categoryRows(current),
      maxExpense: current.maxExpense ? {
        id: current.maxExpense.id,
        amountMinor: current.maxExpense.baseAmountMinor,
        categoryId: current.maxExpense.rootCategoryId,
        leafCategoryId: current.maxExpense.categoryId,
        merchantKey: current.maxExpense.merchantKey,
        date: current.maxExpense.transactionDate
      } : null,
      topCategory: categoryRows(current)[0] || null,
      unconverted: groupUnconverted(current.unconverted),
      comparison: cmp.comparison,
      comparisonReason: cmp.reason,
      monthly: []
    };
    // Month buckets are derived from the same transaction set.
    const startMonth = parseMonthKey(range.start.slice(0, 7));
    const endMonth = parseMonthKey(range.end.slice(0, 7));
    let y = startMonth.year;
    let m = startMonth.month;
    while (y < endMonth.year || (y === endMonth.year && m <= endMonth.month)) {
      const mk = makeMonthKey(y, m);
      const mr = periodRange("month", mk);
      const isFuture = mr.start > snap.effectiveEnd;
      const agg = isFuture ? null : aggregate(scenario, mr, asOf);
      snap.monthly.push({
        key: mk, year: y, month: m, isFuture: !!isFuture,
        hasAny: !!(agg && agg.totals.allRecordCount > 0),
        hasEligible: !!(agg && agg.totals.includedRecordCount > 0),
        incomeMinor: agg ? agg.totals.incomeMinor : 0,
        expenseMinor: agg ? agg.totals.expenseMinor : 0,
        recordDayCount: agg ? agg.recordDayCount : 0
      });
      m += 1;
      if (m > 12) { m = 1; y += 1; }
    }
    snap.primaryInsight = buildPrimaryInsight(snap);
    snap.streakInsight = kind === "month" ? findStreak(scenario, key) : { status: "notApplicable" };
    return snap;
  }

  function billsFor(scenario, categoryId, kind, key, options) {
    const asOf = (options && options.asOf) || AS_OF;
    const range = periodRange(kind, key);
    const snapshotForPeriod = snapshot(scenario, kind, key, { asOf });
    const tree = categoryId === "income-salary" ? [] : (CATEGORY_META[categoryId] ? CATEGORY_META[categoryId].leaves : [categoryId]);
    const allowedIds = categoryId === "income-salary" ? ["income-salary"] : tree;
    const allowed = new Set([categoryId].concat(allowedIds));
    const agg = aggregate(scenario, range, asOf);
    const rows = agg.eligible.filter(function (tx) {
      if (tx.rootCategoryId === categoryId || allowed.has(tx.categoryId)) return true;
      if (tx.rootCategoryId && allowed.has(tx.rootCategoryId)) return true;
      return false;
    }).filter(function (tx) { return tx.type === (categoryId === "income-salary" ? "income" : "expense"); });
    rows.sort(function (a, b) { return b.transactionDate.localeCompare(a.transactionDate) || b.id.localeCompare(a.id); });
    return {
      categoryId,
      kind,
      key,
      range,
      includedCount: rows.length,
      amountMinor: rows.reduce(function (sum, tx) { return sum + tx.baseAmountMinor; }, 0),
      transactions: rows,
      snapshot: snapshotForPeriod,
      unconvertedCount: snapshotForPeriod.totals.unconvertedCount
    };
  }

  function privacyPolicy(mode, options) {
    if (mode === "report") {
      return { amounts: true, percents: true, counts: true, directions: true, categoryNames: true, merchantNames: true, chartValues: true, brand: true };
    }
    if (mode === "reportHidden") {
      // Counts, direction and category names remain useful while reading in
      // public. Money values, percentages, chart labels and chart tables do not.
      return { amounts: false, percents: false, counts: true, directions: true, categoryNames: true, merchantNames: true, chartValues: false, brand: true };
    }
    const o = options || {};
    return {
      amounts: !!o.includeAmounts,
      percents: !!o.includeAmounts,
      counts: false,
      directions: !!(o.includeAmounts || o.includeCategories),
      categoryNames: !!o.includeCategories,
      merchantNames: false,
      chartValues: false,
      brand: !!o.includeBrand
    };
  }

  function buildSharePayload(snapshot, options) {
    const o = { includeAmounts: !!(options && options.includeAmounts), includeCategories: !!(options && options.includeCategories), includeBrand: !!(options && options.includeBrand) };
    const policy = privacyPolicy("share", o);
    const payload = { kind: snapshot.kind, key: snapshot.key, hasContent: false, options: { includeAmounts: o.includeAmounts, includeCategories: o.includeCategories, includeBrand: o.includeBrand } };
    if (policy.brand) payload.brand = "Personal Ledger";
    if (policy.amounts) {
      payload.amounts = {
        expenseMinor: snapshot.totals.expenseMinor,
        previousExpenseMinor: snapshot.comparison ? snapshot.comparison.previousExpenseMinor : null,
        deltaMinor: snapshot.comparison ? snapshot.comparison.expenseDeltaMinor : null,
        percent: snapshot.comparison ? snapshot.comparison.expensePercent : null
      };
    }
    if (policy.categoryNames) {
      const primary = snapshot.primaryInsight;
      if (primary && primary.status === "reported" && primary.categoryChanges) {
        payload.categories = primary.categoryChanges
          .filter(function (row) { return row.categoryId === primary.mainSourceIds[0] || row.categoryId === primary.offsetIds[0]; })
          .map(function (row) {
            const out = { categoryId: row.categoryId, direction: row.deltaMinor > 0 ? "up" : row.deltaMinor < 0 ? "down" : "flat" };
            if (policy.amounts) out.deltaMinor = row.deltaMinor;
            return out;
          });
      } else if (snapshot.topCategory) {
        payload.categories = [{ categoryId: snapshot.topCategory.id, direction: "top" }];
      } else {
        payload.categories = [];
      }
    }
    payload.hasContent = (policy.amounts && snapshot.totals.expenseMinor > 0) ||
      (policy.categoryNames && payload.categories && payload.categories.length > 0);
    return payload;
  }

  global.P4Model = {
    AS_OF, BASE_CURRENCY, SCENARIOS, CATEGORY_ORDER, CATEGORY_META, CATEGORY_TREE, LEAF_TO_ROOT,
    PERIOD_MIN_MONTH, PERIOD_MAX_MONTH, PERIOD_MIN_YEAR, PERIOD_MAX_YEAR,
    REPORTABLE_EPSILON_MINOR, DEFAULT_SHARE_OPTIONS,
    makeMonthKey, parseMonthKey, daysInMonth, periodRange, shiftMonthKey, previousPeriodRange,
    getDefaultSelection, isValidMonthKey, validYear,
    allTransactions, aggregate, snapshot, billsFor, findStreak, strictFourMonthStreak,
    buildPrimaryInsight, privacyPolicy, buildSharePayload, groupUnconverted
  };

  if (typeof module !== "undefined" && module.exports) module.exports = global.P4Model;
})(typeof window !== "undefined" ? window : globalThis);
