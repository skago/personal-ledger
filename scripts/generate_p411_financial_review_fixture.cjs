#!/usr/bin/env node
'use strict';

// Reproducible P4.0.1 prototype -> Swift parity fixture.
// Run from the repository root:
//   node scripts/generate_p411_financial_review_fixture.cjs
// The prototype model is test-only provenance. Nothing in this fixture is
// bundled into the production app target; it lives under PersonalLedgerTests.

const fs = require('node:fs');
const path = require('node:path');
const M = require('../docs/prototypes/p4-financial-review/model.js');

const root = path.resolve(__dirname, '..');
const outputPath = path.join(root, 'PersonalLedgerTests', 'Fixtures',
                             'financial-review-p401-2026.json');

function categoryRecord(id, type, parentId, sortOrder) {
  return {
    id,
    name: `p401-${id}`,
    type,
    parent_id: parentId || null,
    icon: 'tag.fill',
    color: '#5D8AA8',
    sort_order: sortOrder,
    is_active: true,
    is_system: false,
    created_at: '2026-01-01T00:00:00.000Z',
    updated_at: '2026-01-01T00:00:00.000Z',
    custom_icon: null
  };
}

const categories = [];
let sort = 0;
for (const rootId of M.CATEGORY_ORDER) {
  categories.push(categoryRecord(rootId, 'expense', null, sort++));
  for (const leaf of M.CATEGORY_TREE[rootId].leaves) {
    categories.push(categoryRecord(leaf.id, 'expense', rootId, sort++));
  }
}
categories.push(categoryRecord('income-salary', 'income', null, sort++));

function toTransaction(row) {
  return {
    id: row.id,
    type: row.type,
    amount_minor: row.amountMinor,
    transaction_date: row.transactionDate,
    category_id: row.categoryId,
    merchant: row.merchantKey || null,
    note: null,
    created_at: `${row.transactionDate}T12:00:00.000Z`,
    updated_at: `${row.transactionDate}T12:00:00.000Z`,
    import_batch_id: null,
    source_record_id: null,
    original_currency: row.originalCurrency,
    base_currency: row.baseCurrency,
    base_amount_minor: row.baseAmountMinor,
    exchange_rate: row.conversionStatus === 'unconverted' ? null : '1',
    rate_source: row.conversionStatus === 'unconverted' ? null : 'base',
    rate_recorded_at: row.conversionStatus === 'unconverted' ? null : `${row.transactionDate}T12:00:00.000Z`,
    conversion_status: row.conversionStatus
  };
}

const complete = M.allTransactions('complete').map(toTransaction);

const unconverted = M.allTransactions('unconverted').filter((row) =>
  row.conversionStatus === 'unconverted'
).map(toTransaction).map((row) => ({
  ...row,
  // SQLite requires a category for every transaction. Prototype unconverted
  // rows have no category; assign them to a deterministic expense leaf so the
  // normal search page shows extra ineligible rows and the eligible page does
  // not. They remain excluded from every aggregate by conversion_status.
  category_id: 'shopping-digital'
}));
const sparse = M.allTransactions('sparse').map(toTransaction);
const unconvertedOnly = M.allTransactions('unconvertedOnly').map(toTransaction).map((row) => ({
  ...row,
  category_id: 'shopping-digital'
}));

const payload = {
  schema: 1,
  generator: 'scripts/generate_p411_financial_review_fixture.cjs',
  sourcePrototype: 'docs/prototypes/p4-financial-review/model.js',
  sourceCommit: '4b7456b',
  asOf: '2026-12-21',
  baseCurrency: 'CNY',
  coverage: '2024-01-01 through the as-of effective end (2026-12-21), same as prototype complete scenario',
  notes: 'Test-only deterministic fixture. All dates are transaction dates. Unconverted rows were assigned shopping-digital only because the SQLite FK requires a category; their currency/type/amount are unchanged from the prototype.',
  categories,
  completeTransactions: complete,
  unconvertedTransactions: unconverted,
  sparseTransactions: sparse,
  unconvertedOnlyTransactions: unconvertedOnly
};

fs.writeFileSync(outputPath, JSON.stringify(payload, null, 2) + '\n');
console.log(`Wrote ${outputPath}`);
console.log(`categories=${categories.length} complete=${complete.length} unconverted=${unconverted.length} sparse=${sparse.length} unconvertedOnly=${unconvertedOnly.length}`);
