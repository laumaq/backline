import { test } from "node:test";
import assert from "node:assert/strict";
import { stampGroupId, TABLES_WITH_GROUP, setActiveGroup, currentGroupId, gpath, FALLBACK_GROUP_ID } from "../src/lib/groupStamp.ts";

const GID = "00000000-0000-0000-0000-000000000001";

test("stampGroupId ajoute group_id quand absent", () => {
  const out = stampGroupId({ title: "x" }, GID) as Record<string, unknown>;
  assert.equal(out.group_id, GID);
  assert.equal(out.title, "x");
});

test("stampGroupId préserve un group_id explicite (y compris null)", () => {
  const explicit = stampGroupId({ group_id: "abc" }, GID) as Record<
    string,
    unknown
  >;
  assert.equal(explicit.group_id, "abc");
  const nul = stampGroupId({ group_id: null }, GID) as Record<string, unknown>;
  assert.equal(nul.group_id, null);
});

test("stampGroupId gère les tableaux de lignes", () => {
  const out = stampGroupId([{ a: 1 }, { group_id: "autre" }], GID) as Record<
    string,
    unknown
  >[];
  assert.equal(out[0].group_id, GID);
  assert.equal(out[1].group_id, "autre");
});

test("stampGroupId laisse passer les non-objets", () => {
  assert.equal(stampGroupId(null, GID), null);
  assert.equal(stampGroupId("x", GID), "x");
});

test("finances fait partie des tables scopées par group_id", () => {
  assert.ok(TABLES_WITH_GROUP.has("finances"));
});

test("les tables forum ne sont PAS scopées (group_id explicite, null = communauté)", () => {
  assert.ok(!TABLES_WITH_GROUP.has("forum_topics"));
  assert.ok(!TABLES_WITH_GROUP.has("forum_posts"));
  assert.ok(!TABLES_WITH_GROUP.has("forum_votes"));
});

test("groupe actif + gpath : préfixe par le groupe, inchangé hors groupe", () => {
  assert.equal(currentGroupId(), FALLBACK_GROUP_ID);
  setActiveGroup("g-123");
  assert.equal(currentGroupId(), "g-123");
  assert.equal(gpath("g-123", "/tracks"), "/g-123/tracks");
  assert.equal(gpath(null, "/tracks"), "/tracks");
  assert.equal(gpath("g-123", "tracks"), "/g-123/tracks");
  setActiveGroup(null);
  assert.equal(currentGroupId(), FALLBACK_GROUP_ID);
});
