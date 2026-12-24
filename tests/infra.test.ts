// Batterie de tests d'infra : vérifie la cohérence des renommages et des
// fichiers de déploiement ajoutés (self-host, CI, communauté, licence).
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { join, relative } from "node:path";

const ROOT = join(import.meta.dirname, "..");

function walk(dir: string, out: string[] = []): string[] {
  for (const e of readdirSync(dir)) {
    if (["node_modules", ".git", ".next", "build", ".dart_tool"].includes(e)) continue;
    const p = join(dir, e);
    const rel = relative(ROOT, p);
    if (statSync(p).isDirectory()) walk(p, out);
    else out.push(rel);
  }
  return out;
}

const SCAN_DIRS = ["src", "public", "mobile/lib", "mobile/pubspec.yaml", "supabase", "tests", "package.json", "next.config.ts", "docker-compose.yml", "kong.yml", "Dockerfile"];
const BANNED = /black[\s-]?sun|\bbsa\b|bsa[.:]|BsaTheme|PORTAIL INTERNE/i;

test("aucune référence à l'ancien nom nul part dans le code scanné", () => {
  const hits: string[] = [];
  for (const d of SCAN_DIRS) {
    const base = join(ROOT, d);
    if (!existsSync(base)) continue;
    for (const f of statSync(base).isDirectory() ? walk(base) : [d]) {
      if (f === "tests/infra.test.ts") continue; // ce fichier contient les patterns du scan
      const content = readFileSync(join(ROOT, f), "utf8");
      if (BANNED.test(content)) hits.push(f);
    }
  }
  assert.deepEqual(hits, [], `références bannies trouvées dans : ${hits.join(", ")}`);
});

test("clés internes renommées de façon cohérente (producteur = consommateur)", () => {
  const i18n = readFileSync(join(ROOT, "src/lib/i18n.tsx"), "utf8");
  const supa = readFileSync(join(ROOT, "src/lib/supabase.ts"), "utf8");
  const page = readFileSync(join(ROOT, "src/app/[groupId]/tracks/[id]/page.tsx"), "utf8");
  const sw = readFileSync(join(ROOT, "public/sw.js"), "utf8");
  assert.match(i18n, /"backline\.locale"/);
  assert.match(supa, /"backline\.identity"/);
  assert.match(supa, /"backline:identity"/);
  assert.match(page, /`backline\.seek:\$\{id\}`/);
  assert.match(sw, /backline-shell-v1/);
  assert.match(sw, /backline-audio-v1/);
});

test("marque Backline présente là où il faut", () => {
  const nav = readFileSync(join(ROOT, "src/components/AppShell.tsx"), "utf8");
  const layout = readFileSync(join(ROOT, "src/app/layout.tsx"), "utf8");
  const pkg = JSON.parse(readFileSync(join(ROOT, "package.json"), "utf8"));
  assert.match(nav, /\bBackline\b/);
  assert.match(layout, /title: "Backline"/);
  assert.equal(pkg.name, "backline");
  assert.equal(pkg.license, "AGPL-3.0-only");
});

test("manifest PWA valide et renommé", () => {
  const m = JSON.parse(readFileSync(join(ROOT, "public/manifest.webmanifest"), "utf8"));
  assert.equal(m.name, "Backline");
  assert.equal(m.short_name, "Backline");
  assert.ok(!/portail/i.test(m.description));
});

test("BacklineTheme cohérent dans mobile/lib", () => {
  let count = 0;
  for (const f of walk(join(ROOT, "mobile/lib"))) {
    const c = readFileSync(join(ROOT, f), "utf8");
    assert.ok(!/BsaTheme/.test(c), `BsaTheme restant dans ${f}`);
    count += (c.match(/BacklineTheme/g) || []).length;
  }
  assert.ok(count >= 20, `BacklineTheme présent (${count} occurrences)`);
});

test("traductions drawer.footer à jour dans les 7 langues", () => {
  const l10n = readFileSync(join(ROOT, "mobile/lib/l10n/app_localizations.dart"), "utf8");
  const footers = l10n.match(/'drawer\.footer': '[^']+'/g) ?? [];
  assert.equal(footers.length, 7, `7 traductions attendues, trouvé ${footers.length}`);
  for (const f of footers) assert.ok(!/portail|portal|interne|interno|wewnętrzny/i.test(f), f);
});

test("LICENSE = AGPL-3.0", () => {
  const l = readFileSync(join(ROOT, "LICENSE"), "utf8");
  assert.match(l, /GNU AFFERO GENERAL PUBLIC LICENSE/);
  assert.match(l, /Version 3, 29 June 2007/);
});

test("fichiers de déploiement présents", () => {
  for (const f of ["docker-compose.yml", "kong.yml", "Dockerfile", ".dockerignore", ".env.example", "scripts/generate-keys.sh", "supabase/base.sql", "supabase/init/zz-00-init.sh", "supabase/init/zz-03-grants.sql", "docs/SELF-HOST.md", "docs/PAIEMENT.md", "CONTRIBUTING.md", "CODE_OF_CONDUCT.md", ".github/workflows/ci.yml"]) {
    assert.ok(existsSync(join(ROOT, f)), `manquant: ${f}`);
  }
});

test("docker-compose : toutes les variables requises (${VAR:?}) sont documentées dans .env.example", () => {
  const compose = readFileSync(join(ROOT, "docker-compose.yml"), "utf8");
  const envExample = readFileSync(join(ROOT, ".env.example"), "utf8");
  const required = [...compose.matchAll(/\$\{(\w+):\?[^}]*\}/g)].map((m) => m[1]);
  assert.ok(required.length > 0, "aucune variable requise trouvée ?");
  for (const v of new Set(required)) {
    assert.match(envExample, new RegExp(`^${v}=`, "m"), `${v} absent de .env.example`);
  }
});

test("generate-keys.sh produit JWT_SECRET + 2 JWT décodables", () => {
  const out = execFileSync(join(ROOT, "scripts/generate-keys.sh"), { encoding: "utf8" });
  const lines = out.trim().split("\n");
  assert.equal(lines.length, 3);
  const kv = Object.fromEntries(lines.map((l) => l.split("=")));
  assert.ok((kv.JWT_SECRET ?? "").length >= 64);
  for (const k of ["ANON_KEY", "SERVICE_ROLE_KEY"]) {
    const [h, p] = kv[k].split(".");
    const header = JSON.parse(Buffer.from(h, "base64url").toString());
    const payload = JSON.parse(Buffer.from(p, "base64url").toString());
    assert.equal(header.alg, "HS256");
    assert.equal(payload.iss, "supabase");
    assert.ok(payload.exp > payload.iat);
  }
  assert.equal(JSON.parse(Buffer.from(kv.ANON_KEY.split(".")[1], "base64url").toString()).role, "anon");
  assert.equal(JSON.parse(Buffer.from(kv.SERVICE_ROLE_KEY.split(".")[1], "base64url").toString()).role, "service_role");
});

test("CI : lint + test + build configurés", () => {
  const ci = readFileSync(join(ROOT, ".github/workflows/ci.yml"), "utf8");
  for (const step of ["npm ci", "npm run lint", "npm test", "npm run build"]) {
    assert.ok(ci.includes(step), `étape manquante dans CI: ${step}`);
  }
});
