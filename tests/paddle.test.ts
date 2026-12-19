import { test } from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import {
  verifyPaddleSignature,
  parseSubscriptionEvent,
  isSubscriptionEvent,
  PADDLE_PRICES,
} from "../src/lib/paddle.ts";

const SECRET = "test-webhook-secret";

function sign(body: string, ts = String(Math.floor(Date.now() / 1000))): string {
  const h1 = createHmac("sha256", SECRET).update(`${ts}.${body}`).digest("hex");
  return `ts=${ts},h1=${h1}`;
}

test("verifyPaddleSignature accepte une signature valide", () => {
  const body = JSON.stringify({ event_type: "subscription.created" });
  assert.equal(verifyPaddleSignature(body, sign(body), SECRET), true);
});

test("verifyPaddleSignature rejette un body modifié", () => {
  const body = JSON.stringify({ event_type: "subscription.created" });
  const other = JSON.stringify({ event_type: "subscription.canceled" });
  assert.equal(verifyPaddleSignature(other, sign(body), SECRET), false);
});

test("verifyPaddleSignature rejette un vieux timestamp (anti-replay)", () => {
  const body = JSON.stringify({ event_type: "subscription.created" });
  const oldTs = String(Math.floor(Date.now() / 1000) - 3600); // il y a 1 h
  assert.equal(verifyPaddleSignature(body, sign(body, oldTs), SECRET), false);
});

test("verifyPaddleSignature rejette mauvais secret / header absent / malformé", () => {
  const body = "{}";
  assert.equal(verifyPaddleSignature(body, sign(body), "wrong"), false);
  assert.equal(verifyPaddleSignature(body, null, SECRET), false);
  assert.equal(verifyPaddleSignature(body, "h1=abc", SECRET), false);
});

test("isSubscriptionEvent filtre les bons types", () => {
  assert.equal(isSubscriptionEvent("subscription.created"), true);
  assert.equal(isSubscriptionEvent("subscription.canceled"), true);
  assert.equal(isSubscriptionEvent("transaction.completed"), false);
  assert.equal(isSubscriptionEvent("subscription.weird"), false);
});

test("parseSubscriptionEvent: active -> pro, avec group_id en custom_data", () => {
  const ev = {
    event_type: "subscription.activated",
    data: {
      id: "sub_123",
      status: "active",
      customer_id: "ctm_456",
      custom_data: { group_id: "00000000-0000-0000-0000-000000000001" },
    },
  };
  const p = parseSubscriptionEvent(ev);
  assert.equal(p?.plan, "pro");
  assert.equal(p?.groupId, "00000000-0000-0000-0000-000000000001");
  assert.equal(p?.paddleSubscriptionId, "sub_123");
  assert.equal(p?.paddleCustomerId, "ctm_456");
});

test("parseSubscriptionEvent: canceled -> free", () => {
  const p = parseSubscriptionEvent({
    data: { id: "sub_1", status: "canceled", custom_data: { group_id: "g1" } },
  });
  assert.equal(p?.plan, "free");
});

test("parseSubscriptionEvent: data absent -> null", () => {
  assert.equal(parseSubscriptionEvent({ event_type: "x" }), null);
});

test("catalogue: deux prix sandbox présents", () => {
  assert.match(PADDLE_PRICES.pro_monthly, /^pri_/);
  assert.match(PADDLE_PRICES.pro_yearly, /^pri_/);
});
