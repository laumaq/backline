// Smoke test E2E du parcours clé, contre la stack docker locale :
//   signup -> onboarding (groupe) -> login -> création morceau/setlist
//   en user authentifié (RLS) -> lecture scopée -> isolation cross-tenant.
// Usage : stack up (APP_PORT=3080 par défaut), .env chargé, puis :
//   node scripts/e2e-smoke.mjs
import { randomUUID } from "node:crypto";

const API = process.env.API_EXTERNAL_URL ?? "http://localhost:8000";
const APP = process.env.APP_BASE ?? `http://localhost:${process.env.APP_PORT ?? 3080}`;
const ANON = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY ?? process.env.ANON_KEY;

let failures = 0;
function check(name, cond) {
  console.log(`${cond ? "PASS" : "FAIL"}  ${name}`);
  if (!cond) failures++;
}

const email = `e2e-${randomUUID().slice(0, 8)}@backline.local`;
const password = "E2eTest-12345!";

async function api(path, opts = {}) {
  const res = await fetch(`${API}${path}`, {
    ...opts,
    headers: { apikey: ANON, "Content-Type": "application/json", ...opts.headers },
  });
  return res;
}

// 1. signup
let res = await api("/auth/v1/signup", {
  method: "POST",
  body: JSON.stringify({ email, password }),
});
check("signup 200", res.status === 200);
const signupBody = await res.json();
const token = signupBody.access_token;

// 2. onboarding (crée le groupe)
res = await fetch(`${APP}/api/onboarding`, {
  method: "POST",
  headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
  body: JSON.stringify({ group_name: "E2E Smoke", member_name: "E2E" }),
});
const ob = await res.json();
check("onboarding 200 + group_id", res.status === 200 && !!ob.group_id);
const gid = ob.group_id;

// 3. login password -> token avec rôle authenticated
res = await api("/auth/v1/token?grant_type=password", {
  method: "POST",
  body: JSON.stringify({ email, password }),
});
const login = await res.json();
const userToken = login.access_token;
check("login 200 + token", res.status === 200 && !!userToken);

const auth = { Authorization: `Bearer ${userToken}` };

// 4. créer un morceau en user (RLS : group_id forcé par policy)
res = await api("/rest/v1/tracks", {
  method: "POST",
  headers: { ...auth, Prefer: "return=representation" },
  body: JSON.stringify({ title: "E2E Track", file_url: "tracks/e2e.wav", group_id: gid }),
});
const track = await res.json();
check("insert track en user (201 + group_id auto)", res.status === 201 && track[0]?.group_id === gid);

// 5. créer une setlist + item
res = await api("/rest/v1/setlists", {
  method: "POST",
  headers: { ...auth, Prefer: "return=representation" },
  body: JSON.stringify({ name: "E2E Setlist", group_id: gid }),
});
const sl = await res.json();
check("insert setlist (201)", res.status === 201 && sl[0]?.group_id === gid);
res = await api("/rest/v1/setlist_items", {
  method: "POST",
  headers: { ...auth, Prefer: "return=representation" },
  body: JSON.stringify({ setlist_id: sl[0].id, track_id: track[0].id, position: 0, group_id: gid }),
});
check("insert setlist_item (201)", res.status === 201);

// 6. lecture scopée en user
res = await api(`/rest/v1/tracks?select=id,title,group_id`, { headers: auth });
const tracks = await res.json();
check("lecture tracks scopée (uniquement le groupe E2E)", tracks.every((t) => t.group_id === gid) && tracks.length >= 1);

// 7. isolation : insert dans le groupe par défaut doit échouer (403)
res = await api("/rest/v1/tracks", {
  method: "POST",
  headers: auth,
  body: JSON.stringify({ title: "Pwned", file_url: "x.wav", group_id: "00000000-0000-0000-0000-000000000001" }),
});
check("insert cross-tenant -> 403", res.status === 403);

console.log(failures === 0 ? "\nE2E OK" : `\n${failures} échec(s)`);
process.exit(failures === 0 ? 0 : 1);
