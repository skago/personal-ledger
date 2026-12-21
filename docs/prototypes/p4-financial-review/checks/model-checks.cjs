"use strict";

/*
 * P4.0.1 deterministic model checks. No dependencies.
 *
 * Run from anywhere:
 *   node docs/prototypes/p4-financial-review/checks/model-checks.cjs
 *
 * The 156-case baseline matrix mirrors the P4.0 evidence set described in the
 * review: 36 month periods × 4 scenarios + 3 year periods × 4 scenarios.
 * A fifth "unconvertedOnly" scenario adds 39 more cases. Targeted tests cover
 * privacy, insight direction, zero denominators, missing history, hierarchy,
 * count definitions, unconverted exclusion and persistent-change rules.
 *
 * No historical executable 156-case script existed in the checked-out repo;
 * this file rebuilds the matrix from the model and is the reproducible record.
 */

const assert = require("node:assert/strict");
const M = require("../model.js");

let passed = 0;
const failures = [];

function test(name, fn) {
  try {
    fn();
    passed += 1;
  } catch (error) {
    failures.push({ name, message: error && error.stack ? error.stack.split("\n")[0] : String(error) });
  }
}

function approx(actual, expected, epsilon) {
  assert.ok(Math.abs(actual - expected) <= (epsilon || 0.01), "expected " + expected + " got " + actual);
}

const ALL_PERIODS = [];
for (let year = 2024; year <= 2026; year += 1) {
  for (let month = 1; month <= 12; month += 1) {
    ALL_PERIODS.push({ kind: "month", key: year + "-" + String(month).padStart(2, "0") });
  }
  ALL_PERIODS.push({ kind: "year", key: String(year) });
}

function assertSnapshotInvariants(snapshot, scenario) {
  assert.ok(["empty", "unconvertedOnly", "single", "ready"].includes(snapshot.state));
  assert.equal(snapshot.totals.netMinor, snapshot.totals.incomeMinor - snapshot.totals.expenseMinor);
  assert.equal(snapshot.totals.includedRecordCount, snapshot.totals.expenseCount + snapshot.totals.incomeCount);
  assert.equal(snapshot.totals.allRecordCount, snapshot.totals.includedRecordCount + snapshot.totals.unconvertedCount);
  assert.equal(snapshot.categories.reduce(function (sum, row) { return sum + row.amountMinor; }, 0), snapshot.totals.expenseMinor);
  assert.equal(snapshot.monthly.length, snapshot.kind === "year" ? 12 : 1);
  assert.equal(snapshot.monthly.reduce(function (sum, row) { return sum + row.expenseMinor; }, 0), snapshot.totals.expenseMinor);
  assert.equal(snapshot.monthly.reduce(function (sum, row) { return sum + row.incomeMinor; }, 0), snapshot.totals.incomeMinor);
  assert.equal(snapshot.monthly.reduce(function (sum, row) { return sum + row.recordDayCount; }, 0), snapshot.recordDayCount);
  if (snapshot.state === "empty") {
    assert.equal(snapshot.totals.allRecordCount, 0);
    assert.equal(snapshot.unconverted.length, 0);
    assert.equal(snapshot.primaryInsight.reason, "noRecords");
  }
  if (snapshot.state === "unconvertedOnly") {
    assert.equal(snapshot.totals.includedRecordCount, 0);
    assert.equal(snapshot.totals.expenseMinor, 0);
    assert.equal(snapshot.totals.unconvertedCount, snapshot.totals.allRecordCount);
    assert.equal(snapshot.primaryInsight.reason, "noEligibleRecords");
  }
  if (snapshot.state === "single") {
    assert.equal(snapshot.totals.allRecordCount, 1);
    if (snapshot.isComplete) assert.equal(snapshot.primaryInsight.reason, "insufficientData");
  }
  if (!snapshot.isComplete) {
    assert.equal(snapshot.comparison, null);
    if (snapshot.state === "empty") assert.equal(snapshot.primaryInsight.reason, "noRecords");
    else if (snapshot.state === "unconvertedOnly") assert.equal(snapshot.primaryInsight.reason, "noEligibleRecords");
    else assert.equal(snapshot.primaryInsight.reason, "periodIncomplete");
  }
  if (snapshot.comparison) {
    const c = snapshot.comparison;
    assert.equal(c.expenseDeltaMinor, c.currentExpenseMinor - c.previousExpenseMinor);
    assert.equal(c.categoryChanges.reduce(function (sum, row) { return sum + row.deltaMinor; }, 0), c.expenseDeltaMinor);
    for (const row of c.categoryChanges) {
      if (row.previousMinor === 0 || row.currentMinor === 0) assert.equal(row.percent, null);
      else approx(row.percent, ((row.currentMinor - row.previousMinor) / row.previousMinor) * 100, 0.0001);
    }
  }
  if (snapshot.primaryInsight.status === "reported") {
    const p = snapshot.primaryInsight;
    const rows = p.categoryChanges;
    const main = rows.filter(function (row) { return p.mainSourceIds.includes(row.categoryId); });
    const offsets = rows.filter(function (row) { return p.offsetIds.includes(row.categoryId); });
    assert.ok(main.length >= 1);
    assert.equal(p.direction === "increase" || p.direction === "decrease" || p.direction === "flat", true);
    assert.equal(p.changeKind, p.direction === "flat" ? "structureChange" : p.direction);
    for (const row of main) {
      if (p.direction === "increase") assert.ok(row.deltaMinor > 0);
      if (p.direction === "decrease") assert.ok(row.deltaMinor < 0);
    }
    for (const row of offsets) {
      if (p.direction === "increase") assert.ok(row.deltaMinor < 0);
      if (p.direction === "decrease") assert.ok(row.deltaMinor > 0);
    }
    assert.equal(
      p.otherNetMinor + main.reduce(function (sum, row) { return sum + row.deltaMinor; }, 0) + offsets.reduce(function (sum, row) { return sum + row.deltaMinor; }, 0),
      p.total.deltaMinor
    );
  }
  if (snapshot.primaryInsight.status === "noChange") {
    const p = snapshot.primaryInsight;
    assert.equal(p.changeKind, "noChange");
    assert.equal(p.direction, "flat");
    assert.equal(p.total.deltaMinor, 0);
    assert.ok(p.categoryChanges.every(function (row) { return row.deltaMinor === 0; }));
    assert.deepEqual(p.mainSourceIds, []);
    assert.deepEqual(p.offsetIds, []);
    assert.equal(p.otherNetMinor, 0);
    assert.equal(p.tiesMain, false);
  }
  if (snapshot.isComplete && snapshot.kind === "month" && snapshot.key === "2026-12") {
    assert.equal(snapshot.isComplete, false);
  }
  if (scenario === "unconverted" && snapshot.state !== "empty") {
    assert.ok(snapshot.totals.unconvertedCount >= 0);
    assert.equal(snapshot.recordDayCount, snapshot.recordDayCount);
  }
}

// ---- 156-case baseline matrix + 39 unconvertedOnly cases ----
const BASELINE_SCENARIOS = ["complete", "unconverted", "sparse", "empty"];
for (const scenario of BASELINE_SCENARIOS) {
  for (const period of ALL_PERIODS) {
    test("baseline " + scenario + " " + period.kind + " " + period.key, function () {
      assertSnapshotInvariants(M.snapshot(scenario, period.kind, period.key), scenario);
    });
  }
}
for (const period of ALL_PERIODS) {
  test("unconvertedOnly " + period.kind + " " + period.key, function () {
    assertSnapshotInvariants(M.snapshot("unconvertedOnly", period.kind, period.key), "unconvertedOnly");
  });
}

// ---- Exact baseline figures from P4.0 (the prototype contract) ----
test("2026-11 totals and count definitions", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  assert.equal(s.totals.incomeMinor, 2050000);
  assert.equal(s.totals.expenseMinor, 840000);
  assert.equal(s.totals.netMinor, 1210000);
  assert.equal(s.totals.expenseCount, 51);
  assert.equal(s.totals.includedRecordCount, 52);
  assert.equal(s.totals.unconvertedCount, 0);
  assert.equal(s.recordDayCount, 20);
  assert.equal(s.includedRecordDayCount, 20);
  assert.equal(s.maxExpense.amountMinor, 340000);
  assert.equal(s.maxExpense.categoryId, "housing");
});
test("2026-11 category totals equal the contract", function () {
  const expected = { housing: 340000, food: 166000, shopping: 135000, transport: 61000, leisure: 47000, health: 46000, bills: 45000 };
  const s = M.snapshot("complete", "month", "2026-11");
  const actual = Object.fromEntries(s.categories.map(function (row) { return [row.id, row.amountMinor]; }));
  assert.deepEqual(actual, expected);
});
test("2026-10 and month delta", function () {
  const s = M.snapshot("complete", "month", "2026-10");
  assert.equal(s.totals.expenseMinor, 817000);
  assert.equal(s.totals.expenseCount, 49);
  const c = M.snapshot("complete", "month", "2026-11").comparison;
  assert.deepEqual(c.categoryChanges.slice(0, 2).map(function (row) { return [row.categoryId, row.deltaMinor]; }), [["shopping", 54000], ["food", -32000]]);
  assert.equal(c.expenseDeltaMinor, 23000);
  assert.equal(c.expensePercent.toFixed(3), "2.815");
});
test("2025 year is the last complete year", function () {
  const s = M.snapshot("complete", "year", "2025");
  assert.equal(s.totals.incomeMinor, 24600000);
  assert.equal(s.totals.expenseMinor, 9208000);
  assert.equal(s.totals.netMinor, 15392000);
  assert.equal(s.totals.expenseCount, 550);
  assert.equal(s.totals.incomeCount, 13);
  assert.equal(s.recordDayCount, 254);
  assert.equal(s.maxExpense.amountMinor, 340000);
  assert.equal(s.primaryInsight.total.deltaMinor, 907000);
  assert.equal(s.primaryInsight.mainSourceIds[0], "housing");
});
test("2025 monthly expense series matches the contract", function () {
  const s = M.snapshot("complete", "year", "2025");
  assert.deepEqual(s.monthly.map(function (m) { return m.expenseMinor; }),
    [709000, 684000, 757000, 746000, 800000, 768000, 837000, 796000, 732000, 755000, 793000, 831000]);
  assert.equal(s.monthly[6].expenseMinor, 837000);
  assert.equal(s.monthly[1].expenseMinor, 684000);
});
test("2024 year baseline", function () {
  const s = M.snapshot("complete", "year", "2024");
  assert.equal(s.totals.incomeMinor, 22000000);
  assert.equal(s.totals.expenseMinor, 8301000);
  assert.equal(s.comparisonReason, "previousNoRecords");
});
test("2026-12 is current and incomplete", function () {
  const s = M.snapshot("complete", "month", "2026-12");
  assert.equal(s.isComplete, false);
  assert.equal(s.totals.expenseMinor, 596000);
  assert.equal(s.totals.incomeMinor, 2050000);
  assert.equal(s.totals.expenseCount, 28);
  assert.equal(s.recordDayCount, 14);
  assert.equal(s.comparison, null);
  assert.equal(s.primaryInsight.reason, "periodIncomplete");
});
test("2026 year-to-date is not compared", function () {
  const s = M.snapshot("complete", "year", "2026");
  assert.equal(s.totals.expenseMinor, 9528000);
  assert.equal(s.totals.incomeMinor, 25400000);
  assert.equal(s.recordDayCount, 243);
  assert.equal(s.comparison, null);
  assert.equal(s.primaryInsight.reason, "periodIncomplete");
});
test("unconverted scenario keeps eligible totals and count definitions", function () {
  const base = M.snapshot("complete", "month", "2026-11");
  const s = M.snapshot("unconverted", "month", "2026-11");
  assert.equal(s.totals.includedRecordCount, 52);
  assert.equal(s.totals.allRecordCount, 54);
  assert.equal(s.totals.unconvertedCount, 2);
  assert.equal(s.totals.expenseCount, 51);
  assert.equal(s.totals.expenseMinor, base.totals.expenseMinor);
  assert.equal(s.recordDayCount, base.recordDayCount);
  assert.deepEqual(s.unconverted, [{ currency: "USD", type: "expense", amountMinor: 2500, count: 2 }]);
});
test("unconverted 2025 has three excluded records", function () {
  const s = M.snapshot("unconverted", "year", "2025");
  assert.equal(s.totals.unconvertedCount, 3);
  assert.equal(s.totals.expenseMinor, 9208000);
});
test("unconvertedOnly has no eligible records", function () {
  const s = M.snapshot("unconvertedOnly", "month", "2026-11");
  assert.equal(s.state, "unconvertedOnly");
  assert.equal(s.totals.includedRecordCount, 0);
  assert.equal(s.totals.expenseMinor, 0);
  assert.equal(s.totals.unconvertedCount, 2);
  assert.equal(s.primaryInsight.reason, "noEligibleRecords");
});
test("sparse has exactly one included record", function () {
  const s = M.snapshot("sparse", "month", "2026-12");
  assert.equal(s.isComplete, false);
  assert.equal(s.state, "single");
  assert.equal(s.totals.expenseMinor, 6800);
  assert.equal(s.totals.expenseCount, 1);
  assert.equal(s.maxExpense.amountMinor, 6800);
  assert.equal(s.comparisonReason, "periodIncomplete");
  assert.equal(M.snapshot("sparse", "month", "2026-11").state, "empty");
});
test("default selection: latest complete month/year, with the sparse fixture anchored for QA", function () {
  assert.deepEqual(M.getDefaultSelection("complete"), { month: "2026-11", year: 2025 });
  assert.deepEqual(M.getDefaultSelection("unconverted"), { month: "2026-11", year: 2025 });
  assert.deepEqual(M.getDefaultSelection("unconvertedOnly"), { month: "2026-11", year: 2025 });
  assert.deepEqual(M.getDefaultSelection("empty"), { month: "2026-11", year: 2025 });
  assert.deepEqual(M.getDefaultSelection("sparse"), { month: "2026-12", year: 2025 });
});
test("empty has no records", function () {
  const s = M.snapshot("empty", "month", "2026-11");
  assert.equal(s.state, "empty");
  assert.equal(s.totals.allRecordCount, 0);
  assert.equal(s.totals.expenseMinor, 0);
});

// ---- Primary insight direction (regression for the old "always decrease" bug) ----
function row(id, prev, cur) {
  const delta = cur - prev;
  return {
    categoryId: id,
    previousMinor: prev,
    currentMinor: cur,
    deltaMinor: delta,
    percent: prev > 0 && cur > 0 ? (delta / prev) * 100 : null,
    currentCount: cur > 0 ? 1 : 0,
    previousCount: prev > 0 ? 1 : 0,
    kind: cur > 0 && prev === 0 ? "new" : cur === 0 && prev > 0 ? "notRecorded" : delta > 0 ? "increase" : delta < 0 ? "decrease" : "same"
  };
}

function syntheticSnapshot(prev, cur, changes, extra) {
  return Object.assign({
    state: "ready",
    isComplete: true,
    kind: "month",
    key: "2099-01",
    comparison: {
      currentExpenseMinor: cur,
      previousExpenseMinor: prev,
      expenseDeltaMinor: cur - prev,
      expensePercent: prev > 0 && cur > 0 ? ((cur - prev) / prev) * 100 : null,
      categoryChanges: changes,
      previousUnconvertedCount: 0
    },
    comparisonReason: null
  }, extra || {});
}

test("direction: overall increase is led by the largest increase, not a decrease", function () {
  const s = syntheticSnapshot(817000, 840000, [
    row("shopping", 81000, 135000), row("food", 198000, 166000), row("health", 33000, 46000),
    row("transport", 68000, 61000), row("leisure", 51000, 47000), row("bills", 46000, 45000), row("housing", 340000, 340000)
  ]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "reported");
  assert.equal(p.direction, "increase");
  assert.deepEqual(p.mainSourceIds, ["shopping"]);
  assert.deepEqual(p.offsetIds, ["food"]);
  assert.equal(p.otherNetMinor, 1000);
  assert.equal(p.total.deltaMinor, 23000);
});
test("direction: overall decrease is led by the largest decrease", function () {
  const s = syntheticSnapshot(200000, 150000, [row("housing", 120000, 80000), row("shopping", 30000, 40000), row("food", 50000, 30000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.direction, "decrease");
  assert.deepEqual(p.mainSourceIds, ["housing"]);
  assert.deepEqual(p.offsetIds, ["shopping"]);
  assert.equal(p.otherNetMinor, -20000);
});
test("direction: equal total with changed structure is reported as flat structure", function () {
  const s = syntheticSnapshot(100000, 100000, [row("shopping", 20000, 50000), row("food", 50000, 20000), row("housing", 30000, 30000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "reported");
  assert.equal(p.direction, "flat");
  assert.equal(p.changeKind, "structureChange");
  assert.equal(p.structural, true);
  assert.equal(p.tiesMain, true);
  assert.deepEqual(p.mainSourceIds.slice().sort(), ["food", "shopping"]);
});
test("direction: previous zero does not invent a growth percentage", function () {
  const s = syntheticSnapshot(0, 10000, [row("shopping", 0, 10000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "previousZero");
  assert.equal(p.total.percent, null);
  assert.equal(p.total.deltaMinor, 10000);
});
test("direction: a new category is labelled without a percent", function () {
  const s = syntheticSnapshot(100000, 110000, [row("shopping", 0, 10000), row("food", 100000, 100000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.direction, "increase");
  assert.deepEqual(p.mainSourceIds, ["shopping"]);
  const changed = p.categoryChanges.find(function (x) { return x.categoryId === "shopping"; });
  assert.equal(changed.kind, "new");
  assert.equal(changed.percent, null);
});
test("direction: current missing is not described as a 100% fall", function () {
  const s = syntheticSnapshot(110000, 100000, [row("shopping", 10000, 0), row("food", 100000, 100000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.direction, "decrease");
  assert.deepEqual(p.mainSourceIds, ["shopping"]);
  const changed = p.categoryChanges.find(function (x) { return x.categoryId === "shopping"; });
  assert.equal(changed.kind, "notRecorded");
  assert.equal(changed.percent, null);
});
test("direction: a category larger than the total change still shows the total direction", function () {
  const s = syntheticSnapshot(100000, 110000, [row("shopping", 30000, 80000), row("food", 70000, 30000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.direction, "increase");
  assert.deepEqual(p.mainSourceIds, ["shopping"]);
  assert.deepEqual(p.offsetIds, ["food"]);
  assert.equal(p.total.deltaMinor, 10000);
});
test("direction: equal top changes are both kept, not arbitrarily tie-broken", function () {
  const s = syntheticSnapshot(100000, 110000, [row("shopping", 20000, 30000), row("leisure", 20000, 30000), row("food", 60000, 50000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.tiesMain, true);
  assert.deepEqual(p.mainSourceIds.slice().sort(), ["leisure", "shopping"]);
  assert.deepEqual(p.offsetIds, ["food"]);
});
test("direction: one minor unit increase is reported without a fixed threshold", function () {
  const s = syntheticSnapshot(100000, 100001, [row("food", 100000, 100001)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "reported");
  assert.equal(p.changeKind, "increase");
  assert.equal(p.direction, "increase");
  assert.equal(p.total.deltaMinor, 1);
  assert.deepEqual(p.mainSourceIds, ["food"]);
});
test("direction: exactly equal totals and categories are noChange", function () {
  const s = syntheticSnapshot(100000, 100000, [row("food", 100000, 100000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "noChange");
  assert.equal(p.changeKind, "noChange");
  assert.equal(p.total.deltaMinor, 0);
  assert.deepEqual(p.mainSourceIds, []);
  assert.deepEqual(p.offsetIds, []);
  assert.equal(p.otherNetMinor, 0);
});
test("direction: a small non-zero net change follows its sign even when categories move a lot", function () {
  const s = syntheticSnapshot(100000, 100100, [row("shopping", 30000, 80000), row("food", 70000, 20100)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "reported");
  assert.equal(p.changeKind, "increase");
  assert.equal(p.direction, "increase");
  assert.deepEqual(p.mainSourceIds, ["shopping"]);
  assert.deepEqual(p.offsetIds, ["food"]);
  assert.equal(p.otherNetMinor, 0);
});
test("direction: equal-sized offsetting decreases are all kept", function () {
  const s = syntheticSnapshot(150000, 200000, [row("a", 30000, 150000), row("b", 60000, 25000), row("c", 60000, 25000)]);
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "reported");
  assert.equal(p.changeKind, "increase");
  assert.deepEqual(p.mainSourceIds, ["a"]);
  assert.deepEqual(p.offsetIds.slice().sort(), ["b", "c"]);
  assert.equal(p.otherNetMinor, 0);
});
test("direction: previous included records with zero expense is previousZero, not a percentage", function () {
  const s = syntheticSnapshot(0, 10000, [row("food", 0, 10000)]);
  assert.equal(M.buildPrimaryInsight(s).status, "previousZero");
});
test("direction: no expense on either side is unavailable", function () {
  const s = syntheticSnapshot(0, 0, []);
  assert.equal(M.buildPrimaryInsight(s).status, "unavailable");
});
test("direction: missing history is stated, not compared", function () {
  const s = syntheticSnapshot(100000, 110000, [row("food", 100000, 110000)], { comparison: null, comparisonReason: "insufficientHistory" });
  const p = M.buildPrimaryInsight(s);
  assert.equal(p.status, "unavailable");
  assert.equal(p.reason, "insufficientHistory");
});
test("direction: real incomplete month generates no primary insight", function () {
  const s = M.snapshot("complete", "month", "2026-12");
  assert.equal(s.primaryInsight.status, "unavailable");
  assert.equal(s.primaryInsight.reason, "periodIncomplete");
});
test("direction: unconverted rows do not change the main insight amounts", function () {
  const base = M.snapshot("complete", "month", "2026-11").primaryInsight;
  const u = M.snapshot("unconverted", "month", "2026-11").primaryInsight;
  assert.equal(u.total.currentMinor, base.total.currentMinor);
  assert.equal(u.total.deltaMinor, base.total.deltaMinor);
  assert.equal(u.mainSourceIds[0], "shopping");
});

// ---- Persistent change: 4 complete months, 3 changes, no zero fill ----
test("streak: 2026-11 transport is 4 complete months and 3 falls", function () {
  const s = M.snapshot("complete", "month", "2026-11").streakInsight;
  assert.equal(s.status, "reported");
  assert.equal(s.categoryId, "transport");
  assert.deepEqual(s.months, ["2026-08", "2026-09", "2026-10", "2026-11"]);
  assert.deepEqual(s.values, [82000, 76000, 68000, 61000]);
  assert.deepEqual(s.counts, [8, 8, 7, 6]);
  assert.equal(s.direction, "decrease");
  assert.equal(s.months.length, 4);
  assert.equal(s.changes, 3);
});
test("streak: incomplete current month cannot generate", function () {
  assert.equal(M.findStreak("complete", "2026-12").status, "unavailable");
  assert.equal(M.findStreak("complete", "2026-12").reason, "periodIncomplete");
});
test("streak: a non-monotonic month does not generate", function () {
  assert.equal(M.findStreak("complete", "2026-09").status, "none");
});
test("streak: missing month keys are not filled with zero", function () {
  assert.equal(M.strictFourMonthStreak(["2026-08", "2026-09", "2026-11", "2026-12"], [82000, 76000, 68000, 61000], [8, 8, 7, 6]), null);
});
test("streak: a zero value or zero count breaks the chain", function () {
  assert.equal(M.strictFourMonthStreak(["2026-08", "2026-09", "2026-10", "2026-11"], [82000, 0, 68000, 61000], [8, 0, 7, 6]), null);
  assert.equal(M.strictFourMonthStreak(["2026-08", "2026-09", "2026-10", "2026-11"], [82000, 76000, 68000, 61000], [8, 0, 7, 6]), null);
});
test("streak: equal adjacent values are not a strict change", function () {
  assert.equal(M.strictFourMonthStreak(["2026-08", "2026-09", "2026-10", "2026-11"], [82000, 82000, 68000, 61000], [8, 8, 7, 6]), null);
});
test("streak: rising series is detected with the same rules", function () {
  const s = M.strictFourMonthStreak(["2025-01", "2025-02", "2025-03", "2025-04"], [100, 200, 300, 400], [1, 1, 1, 1]);
  assert.equal(s.direction, "increase");
});
test("streak: fewer than 4 months cannot qualify", function () {
  assert.equal(M.strictFourMonthStreak(["2026-09", "2026-10", "2026-11"], [76000, 68000, 61000], [8, 7, 6]), null);
});

// ---- Root category includes all children; bills come from the same rows ----
test("hierarchy: every month's root categories equal the sum of bill rows", function () {
  for (const period of ALL_PERIODS.filter(function (p) { return p.kind === "month"; })) {
    const s = M.snapshot("complete", "month", period.key);
    for (const category of s.categories) {
      const bills = M.billsFor("complete", category.id, "month", period.key);
      assert.equal(bills.amountMinor, category.amountMinor, period.key + " " + category.id);
      assert.equal(bills.includedCount, category.count, period.key + " " + category.id + " count");
      const leaves = new Set(bills.transactions.map(function (tx) { return tx.categoryId; }));
      for (const leaf of leaves) assert.ok(M.CATEGORY_META[category.id].leaves.includes(leaf), "unexpected child " + leaf);
    }
  }
});
test("bills: 2026-11 shopping and 2026-10 shopping match comparison", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const now = M.billsFor("complete", "shopping", "month", "2026-11");
  const prev = M.billsFor("complete", "shopping", "month", "2026-10");
  assert.equal(now.amountMinor, 135000);
  assert.equal(now.includedCount, 13);
  assert.equal(prev.amountMinor, 81000);
  assert.equal(prev.includedCount, 8);
  const rowNow = s.comparison.categoryChanges.find(function (x) { return x.categoryId === "shopping"; });
  assert.equal(rowNow.currentCount, now.includedCount);
  assert.equal(rowNow.previousCount, prev.includedCount);
});
test("bills: root filter includes multiple children", function () {
  const b = M.billsFor("complete", "food", "month", "2026-11");
  const leaves = new Set(b.transactions.map(function (tx) { return tx.categoryId; }));
  assert.ok(leaves.has("food-dining"));
  assert.ok(leaves.has("food-groceries"));
  assert.ok(b.transactions.every(function (tx) { return tx.rootCategoryId === "food"; }));
});
test("bills: all rows sum to the root total and month total", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  let sum = 0;
  let n = 0;
  for (const category of M.CATEGORY_ORDER) {
    const b = M.billsFor("complete", category, "month", "2026-11");
    sum += b.amountMinor;
    n += b.includedCount;
  }
  assert.equal(sum, s.totals.expenseMinor);
  assert.equal(n, s.totals.expenseCount);
  assert.equal(n, 51);
});
test("bills: month 2025 housing equals annual housing", function () {
  const y = M.snapshot("complete", "year", "2025");
  const annual = y.categories.find(function (x) { return x.id === "housing"; });
  const b = M.billsFor("complete", "housing", "year", "2025");
  assert.equal(annual.amountMinor, 4080000);
  assert.equal(b.amountMinor, annual.amountMinor);
  assert.equal(b.includedCount, 12);
});
test("bills: unconverted scenario does not change any included bill list", function () {
  const a = M.billsFor("complete", "shopping", "month", "2026-11");
  const b = M.billsFor("unconverted", "shopping", "month", "2026-11");
  assert.equal(b.amountMinor, a.amountMinor);
  assert.equal(b.includedCount, a.includedCount);
  assert.deepEqual(b.transactions.map(function (x) { return x.id; }), a.transactions.map(function (x) { return x.id; }));
  assert.equal(b.snapshot.totals.unconvertedCount, 2);
});
test("bills: four streak months match streak values and counts", function () {
  const streak = M.snapshot("complete", "month", "2026-11").streakInsight;
  streak.months.forEach(function (key, index) {
    const b = M.billsFor("complete", "transport", "month", key);
    assert.equal(b.amountMinor, streak.values[index]);
    assert.equal(b.includedCount, streak.counts[index]);
  });
});
test("bills: all returned rows are eligible and of the requested type", function () {
  for (const category of M.CATEGORY_ORDER) {
    const b = M.billsFor("unconverted", category, "month", "2026-11");
    assert.ok(b.transactions.every(function (tx) { return tx.conversionStatus === "converted" && tx.type === "expense"; }));
    assert.equal(b.includedCount, b.transactions.length);
    for (let i = 1; i < b.transactions.length; i += 1) {
      assert.ok(b.transactions[i - 1].transactionDate >= b.transactions[i].transactionDate);
    }
  }
});
test("category identity survives display-name change (stable id, not label, drives query)", function () {
  // The label may change at any time. Only the stable category id is the
  // query contract; a localized display label is not accepted as a filter id.
  const byLabel = M.billsFor("complete", "购物", "month", "2026-11");
  const byId = M.billsFor("complete", "shopping", "month", "2026-11");
  assert.equal(byLabel.includedCount, 0);
  assert.equal(byId.includedCount, 13);
  assert.equal(byId.amountMinor, 135000);
  assert.ok(byId.transactions.every(function (tx) { return tx.rootCategoryId === "shopping"; }));
});

// ---- Privacy matrix and share-output model ----
const hidden = M.privacyPolicy("reportHidden");
const report = M.privacyPolicy("report");
test("privacy: report mode allows all report fields", function () {
  assert.deepEqual(Object.keys(report).sort(), ["amounts", "brand", "categoryNames", "chartValues", "counts", "directions", "merchantNames", "percents"]);
  assert.ok(Object.values(report).every(Boolean));
});
test("privacy: report-hidden hides amounts, percents and chart values but keeps counts/directions/names", function () {
  assert.equal(hidden.amounts, false);
  assert.equal(hidden.percents, false);
  assert.equal(hidden.chartValues, false);
  assert.equal(hidden.counts, true);
  assert.equal(hidden.directions, true);
  assert.equal(hidden.categoryNames, true);
  assert.equal(hidden.merchantNames, true);
});
test("privacy: default share policy allows nothing", function () {
  const p = M.privacyPolicy("share", M.DEFAULT_SHARE_OPTIONS);
  assert.ok(Object.values(p).every(function (v) { return v === false; }));
});
test("privacy: share allows only explicitly chosen categories", function () {
  const amounts = M.privacyPolicy("share", { includeAmounts: true, includeCategories: false, includeBrand: false });
  assert.equal(amounts.amounts, true);
  assert.equal(amounts.percents, true);
  assert.equal(amounts.categoryNames, false);
  assert.equal(amounts.counts, false);
  assert.equal(amounts.merchantNames, false);
  assert.equal(amounts.chartValues, false);
  const cats = M.privacyPolicy("share", { includeAmounts: false, includeCategories: true, includeBrand: false });
  assert.equal(cats.amounts, false);
  assert.equal(cats.percents, false);
  assert.equal(cats.categoryNames, true);
  assert.equal(cats.directions, true);
  assert.equal(cats.counts, false);
});
test("share: default payload has no content, no amount, no category, no brand", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, M.DEFAULT_SHARE_OPTIONS);
  assert.equal(p.hasContent, false);
  assert.equal(p.amounts, undefined);
  assert.equal(p.categories, undefined);
  assert.equal(p.brand, undefined);
  assert.ok(!/840000|8,400|23000|230\.00/.test(JSON.stringify(p)));
});
test("share: amounts-only excludes category names and brands", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: true, includeCategories: false, includeBrand: false });
  assert.equal(p.hasContent, true);
  assert.equal(p.amounts.expenseMinor, 840000);
  assert.equal(p.amounts.deltaMinor, 23000);
  assert.equal(p.categories, undefined);
  assert.equal(p.brand, undefined);
  assert.ok(!/shopping|food|购物|餐饮/.test(JSON.stringify(p)));
});
test("share: categories-only omits all amount fields", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: false, includeCategories: true, includeBrand: false });
  assert.equal(p.hasContent, true);
  assert.equal(p.amounts, undefined);
  assert.ok(Array.isArray(p.categories));
  assert.equal(p.categories.length, 2);
  assert.ok(p.categories.every(function (row) { return row.deltaMinor === undefined; }));
  assert.ok(!/840000|8400|23000|230\.00|135000|54000/.test(JSON.stringify(p)));
});
test("share: with both toggles, category names and deltas are present", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: true, includeCategories: true, includeBrand: true });
  assert.equal(p.categories.length, 2);
  assert.equal(p.categories[0].deltaMinor, 54000);
  assert.equal(p.categories[1].deltaMinor, -32000);
  assert.equal(p.brand, "Personal Ledger");
});
test("share: brand only is not content", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: false, includeCategories: false, includeBrand: true });
  assert.equal(p.hasContent, false);
  assert.equal(p.brand, "Personal Ledger");
  assert.equal(p.amounts, undefined);
  assert.equal(p.categories, undefined);
});
test("share: forbidden personal fields never enter the payload", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: true, includeCategories: true, includeBrand: true });
  const text = JSON.stringify(p);
  for (const key of ["merchant", "merchantKey", "note", "tag", "tagIds", "transactionId", "databaseId", "userId", "originalCurrency", "transactionDate"]) {
    assert.ok(!text.includes('"' + key + '"'), "payload must not include " + key);
  }
});
test("share: no hidden category leaks when categories are off", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: true, includeCategories: false, includeBrand: false });
  const text = JSON.stringify(p);
  for (const name of ["购物", "餐饮", "shopping", "food"]) assert.ok(!text.includes(name));
});
test("share: empty state has no content even with all toggles", function () {
  const s = M.snapshot("empty", "month", "2026-11");
  const p = M.buildSharePayload(s, { includeAmounts: true, includeCategories: true, includeBrand: true });
  assert.equal(p.hasContent, false);
  assert.equal(p.amounts.expenseMinor, 0);
});
test("share: no percentage when denominator is zero", function () {
  const s = syntheticSnapshot(0, 10000, [row("food", 0, 10000)]);
  s.totals = { expenseMinor: 10000 };
  const p = M.buildSharePayload(s, { includeAmounts: true, includeCategories: false, includeBrand: false });
  assert.equal(p.amounts.percent, null);
});

// ---- Counts, days, unconverted, statuses ----
test("counts: all-record, included, expense, income, unconverted, days are distinct", function () {
  const s = M.snapshot("unconverted", "month", "2026-11");
  assert.deepEqual({
    all: s.totals.allRecordCount,
    included: s.totals.includedRecordCount,
    expense: s.totals.expenseCount,
    income: s.totals.incomeCount,
    unconverted: s.totals.unconvertedCount,
    days: s.recordDayCount,
    includedDays: s.includedRecordDayCount
  }, { all: 54, included: 52, expense: 51, income: 1, unconverted: 2, days: 20, includedDays: 20 });
});
test("counts: normal month keeps allRecordCount == includedRecordCount", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  assert.equal(s.totals.allRecordCount, 52);
  assert.equal(s.totals.includedRecordCount, 52);
  assert.equal(s.totals.expenseCount, 51);
  assert.equal(s.totals.incomeCount, 1);
});
test("counts: record days count transaction dates, not row count", function () {
  const s = M.snapshot("complete", "month", "2026-11");
  const dates = new Set(M.allTransactions("complete")
    .filter(function (tx) { return tx.transactionDate.slice(0, 7) === "2026-11"; })
    .map(function (tx) { return tx.transactionDate; }));
  assert.equal(s.recordDayCount, dates.size);
  assert.ok(s.recordDayCount < s.totals.allRecordCount);
});
test("counts: unconverted fixture did not alter record-day count", function () {
  for (const kindKey of ["month", "year"]) {
    const a = M.snapshot("complete", kindKey, kindKey === "month" ? "2026-11" : "2025");
    const b = M.snapshot("unconverted", kindKey, kindKey === "month" ? "2026-11" : "2025");
    assert.equal(b.recordDayCount, a.recordDayCount);
  }
});
test("counts: month/year row counts are derived from transactions, not a separate total", function () {
  const month = M.snapshot("complete", "month", "2025-05");
  const year = M.snapshot("complete", "year", "2025");
  assert.equal(month.totals.expenseCount, M.allTransactions("complete").filter(function (tx) {
    return tx.transactionDate.slice(0, 7) === "2025-05" && tx.type === "expense" && tx.conversionStatus === "converted";
  }).length);
  assert.equal(year.totals.expenseCount, M.allTransactions("complete").filter(function (tx) {
    return tx.transactionDate.slice(0, 4) === "2025" && tx.type === "expense" && tx.conversionStatus === "converted";
  }).length);
});
test("unconverted: excluded from aggregate and from bill rows", function () {
  const s = M.snapshot("unconverted", "month", "2026-11");
  assert.equal(s.totals.expenseMinor, 840000);
  assert.ok(s.unconverted.every(function (row) { return row.currency === "USD"; }));
  const billIds = M.billsFor("unconverted", "food", "month", "2026-11").transactions.map(function (t) { return t.id; });
  assert.ok(!billIds.some(function (id) { return id.indexOf("unconverted") !== -1; }));
});
test("period rules: month compares with previous natural month, regardless of day count", function () {
  const s = M.snapshot("complete", "month", "2025-03"); // 31 days, previous Feb has 28
  assert.equal(s.comparison.previousRange.start, "2025-02-01");
  assert.equal(s.comparison.previousRange.end, "2025-02-28");
  assert.equal(s.comparison.previousExpenseMinor, 684000);
});
test("period rules: year compares with previous natural year", function () {
  const s = M.snapshot("complete", "year", "2025");
  assert.equal(s.comparison.previousRange.start, "2024-01-01");
  assert.equal(s.comparison.previousRange.end, "2024-12-31");
  assert.equal(s.comparison.previousExpenseMinor, 8301000);
  assert.equal(s.comparison.expensePercent.toFixed(3), "10.926");
});
test("period rules: leap day comparison uses natural calendar dates", function () {
  const s = M.snapshot("complete", "month", "2024-03");
  assert.equal(s.comparison.previousRange.end, "2024-02-29");
  assert.equal(s.comparison.previousRange.start, "2024-02-01");
});
test("period rules: 2024 started with no comparison history", function () {
  const s = M.snapshot("complete", "month", "2024-01");
  assert.equal(s.comparison, null);
  assert.equal(s.comparisonReason, "previousNoRecords");
});
test("period rules: the first fully covered previous month can be compared", function () {
  const snap = M.snapshot("complete", "month", "2024-02");
  assert.equal(snap.ledgerEarliest, "2024-01-01");
  assert.equal(snap.comparison.previousRange.start, "2024-01-01");
  assert.ok(snap.comparison !== null);
});

// ---- P4.1.2-A: the final calendar day is still part of the open month ----
test("completion boundary: the last day is incomplete, the next day completes the month", function () {
  const cases = [
    ["2026-11", "2026-11-29", false],
    ["2026-11", "2026-11-30", false],
    ["2026-11", "2026-12-01", true],
    ["2026-01", "2026-01-31", false],
    ["2026-01", "2026-02-01", true],
    ["2025-02", "2025-02-28", false],
    ["2025-02", "2025-03-01", true],
    ["2024-02", "2024-02-29", false],
    ["2024-02", "2024-03-01", true],
    ["2026-12", "2026-12-31", false],
    ["2026-12", "2027-01-01", true]
  ];
  for (const c of cases) {
    const s = M.snapshot("complete", "month", c[0], { asOf: c[1] });
    assert.equal(s.isComplete, c[2], c[0] + " asOf " + c[1]);
    if (!s.isComplete) {
      assert.equal(s.comparison, null);
      assert.equal(s.comparisonReason, "periodIncomplete");
    }
  }
});
test("completion boundary: last-day totals stay current and comparison opens after month end", function () {
  const lastDay = M.snapshot("complete", "month", "2026-11", { asOf: "2026-11-30" });
  assert.equal(lastDay.effectiveEnd, "2026-11-30");
  assert.equal(lastDay.totals.expenseMinor, 840000);
  assert.equal(lastDay.comparison, null);
  const nextDay = M.snapshot("complete", "month", "2026-11", { asOf: "2026-12-01" });
  assert.equal(nextDay.isComplete, true);
  assert.equal(nextDay.comparison.expenseDeltaMinor, 23000);
});

// ---- Output sanity ----
if (failures.length) {
  console.error("MODEL CHECKS: " + passed + " passed, " + failures.length + " failed");
  for (const f of failures) console.error("- " + f.name + ": " + f.message);
  process.exitCode = 1;
} else {
  console.log("MODEL CHECKS: " + passed + " passed, 0 failed");
  console.log("Baseline matrix: 156 (39 periods × 4 scenarios) + 39 unconvertedOnly = 195");
}
