import { test } from "node:test";
import assert from "node:assert/strict";
import {
  buildNotifications,
  shouldNotify,
  NOTIF_MODE_LABELS,
} from "../src/lib/notifications.ts";

const prefs = (over: Record<string, boolean> = {}) => ({
  on_comment: true,
  on_task: true,
  on_event: true,
  on_poll: true,
  on_chat: true,
  ...over,
});

test("shouldNotify sans prefs = true (défaut tout recevoir)", () => {
  assert.equal(shouldNotify(null, "chat"), true);
  assert.equal(shouldNotify(undefined, "poll"), true);
});

test("shouldNotify respecte le toggle par type", () => {
  assert.equal(shouldNotify(prefs({ on_chat: false }), "chat"), false);
  assert.equal(shouldNotify(prefs({ on_chat: false }), "task"), true);
});

test("buildNotifications exclut l'auteur et les types désactivés", () => {
  const rows = buildNotifications(
    [
      { id: "me", prefs: prefs() },
      { id: "a", prefs: prefs() },
      { id: "b", prefs: prefs({ on_event: false }) },
      { id: "c", prefs: null },
    ],
    "event",
    "me",
    () => ({ title: "Répète", body: null, link: "/planning" })
  );
  assert.deepEqual(
    rows.map((r) => r.member_id).sort(),
    ["a", "c"]
  );
  assert.ok(rows.every((r) => r.type === "event" && r.actor_id === "me"));
});

test("buildNotifications sans auteur n'exclut personne", () => {
  const rows = buildNotifications(
    [{ id: "a" }, { id: "b" }].map((m) => ({ ...m, prefs: prefs() })),
    "chat",
    null,
    () => ({ title: "msg", body: null, link: "/chat" })
  );
  assert.equal(rows.length, 2);
});

test("3 modes de réception exposés", () => {
  assert.deepEqual(Object.keys(NOTIF_MODE_LABELS).sort(), [
    "daily",
    "hourly",
    "immediate",
  ]);
});
