import { test } from "node:test";
import assert from "node:assert/strict";
import { tallyVotes, myChoice } from "../src/lib/polls.ts";

test("tally compte yes/no/maybe", () => {
  const t = tallyVotes([
    { member_id: "a", choice: "yes" },
    { member_id: "b", choice: "yes" },
    { member_id: "c", choice: "maybe" },
    { member_id: "d", choice: "no" },
  ]);
  assert.deepEqual(t, { yes: 2, no: 1, maybe: 1, total: 4 });
});

test("tally vide", () => {
  assert.deepEqual(tallyVotes([]), { yes: 0, no: 0, maybe: 0, total: 0 });
});

test("tally ignore les choix inconnus du total choix valides", () => {
  const t = tallyVotes([
    { member_id: "a", choice: "yes" },
    { member_id: "b", choice: "???" },
  ]);
  assert.equal(t.yes, 1);
  assert.equal(t.total, 2);
});

test("myChoice retourne le dernier vote du membre", () => {
  const votes = [
    { member_id: "a", choice: "yes" },
    { member_id: "a", choice: "no" },
    { member_id: "b", choice: "maybe" },
  ];
  assert.equal(myChoice(votes, "a"), "no");
  assert.equal(myChoice(votes, "b"), "maybe");
  assert.equal(myChoice(votes, "c"), null);
  assert.equal(myChoice(votes, null), null);
});
