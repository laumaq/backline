import { test } from "node:test";
import assert from "node:assert/strict";
import {
  getDefaultGroupId,
  getGroupId,
  setGroupId,
} from "../src/lib/groupId.ts";

test("sans session, repli sur le groupe par défaut", () => {
  setGroupId(null);
  assert.equal(getGroupId(), getDefaultGroupId());
});

test("setGroupId scoped les requêtes sur le groupe de l'utilisateur", () => {
  setGroupId("11111111-1111-1111-1111-111111111111");
  assert.equal(getGroupId(), "11111111-1111-1111-1111-111111111111");
});

test("setGroupId(null) réinitialise le groupe par défaut (déconnexion)", () => {
  setGroupId("11111111-1111-1111-1111-111111111111");
  setGroupId(null);
  assert.equal(getGroupId(), getDefaultGroupId());
});
