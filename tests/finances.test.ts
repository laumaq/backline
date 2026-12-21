import { test } from "node:test";
import assert from "node:assert/strict";
import { computeBalances, groupCash, type FinanceRow } from "../src/lib/finances.ts";

const members = [
  { id: "m1", name: "Laurent" },
  { id: "m2", name: "Sam" },
];

test("dépense payée par m1 -> solde positif pour m1", () => {
  const rows: FinanceRow[] = [
    { kind: "expense", amount: 50, paid_by: "m1", paid_to: null },
  ];
  const b = computeBalances(rows, members);
  assert.equal(b.find((x) => x.member_id === "m1")?.balance, 50);
  assert.equal(b.find((x) => x.member_id === "m2")?.balance, 0);
});

test("remboursement annule la dépense", () => {
  const rows: FinanceRow[] = [
    { kind: "expense", amount: 50, paid_by: "m1", paid_to: null },
    { kind: "reimbursement", amount: 50, paid_by: "m2", paid_to: "m1" },
  ];
  const b = computeBalances(rows, members);
  assert.equal(b.find((x) => x.member_id === "m1")?.balance, 0);
  assert.equal(b.find((x) => x.member_id === "m2")?.balance, -50);
});

test("recette encaissée = trésorerie détenue par le membre", () => {
  const rows: FinanceRow[] = [
    { kind: "income", amount: 100, paid_by: "m2", paid_to: null },
  ];
  const b = computeBalances(rows, members);
  assert.equal(b.find((x) => x.member_id === "m2")?.balance, 100);
});

test("groupCash = incomes - expenses (remboursements neutres)", () => {
  const rows: FinanceRow[] = [
    { kind: "income", amount: 200, paid_by: "m2", paid_to: null },
    { kind: "expense", amount: 80, paid_by: "m1", paid_to: null },
    { kind: "reimbursement", amount: 80, paid_by: "m2", paid_to: "m1" },
  ];
  assert.equal(groupCash(rows), 120);
});

test("tri par solde décroissant et arrondi", () => {
  const rows: FinanceRow[] = [
    { kind: "expense", amount: 10.005, paid_by: "m1", paid_to: null },
    { kind: "expense", amount: 30, paid_by: "m2", paid_to: null },
  ];
  const b = computeBalances(rows, members);
  assert.equal(b[0].member_id, "m2");
  assert.equal(b[1].member_id, "m1");
  assert.equal(b[1].balance, 10.01);
});
