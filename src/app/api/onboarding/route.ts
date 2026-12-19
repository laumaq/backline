// Onboarding : après signUp Auth, crée le groupe (tenant) et le membre lié.
// Appelée avec le token de session du nouvel utilisateur.
// Body: { group_name, member_name? }  →  { group_id }
import { NextRequest, NextResponse } from "next/server";
import { supabaseAdmin } from "@/lib/supabaseServer";
import { clientKey, rateLimit } from "@/lib/ratelimit";

function slugify(name: string): string {
  return (
    name
      .toLowerCase()
      .normalize("NFD")
      .replace(/[̀-ͯ]/g, "")
      .replace(/[^a-z0-9]+/g, "-")
      .replace(/^-+|-+$/g, "")
      .slice(0, 40) || "groupe"
  );
}

export async function POST(req: NextRequest) {
  if (!rateLimit("onboarding:" + clientKey(req), 5, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }

  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (!token) return NextResponse.json({ error: "token requis" }, { status: 401 });

  const { group_name, member_name } = (await req.json().catch(() => ({}))) as {
    group_name?: string;
    member_name?: string;
  };
  const name = group_name?.trim().slice(0, 60);
  if (!name) {
    return NextResponse.json({ error: "group_name requis" }, { status: 400 });
  }

  const supa = supabaseAdmin();
  const { data: userData, error: uerr } = await supa.auth.getUser(token);
  if (uerr || !userData.user) {
    return NextResponse.json({ error: "utilisateur introuvable" }, { status: 401 });
  }
  const userId = userData.user.id;

  // déjà un membre ? (idempotent)
  const { data: existing } = await supa
    .from("members")
    .select("group_id")
    .eq("user_id", userId)
    .maybeSingle();
  if (existing?.group_id) {
    return NextResponse.json({ group_id: existing.group_id, existing: true });
  }

  // slug unique
  let slug = slugify(name);
  for (let i = 2; ; i++) {
    const { data: clash } = await supa.from("groups").select("id").eq("slug", slug).maybeSingle();
    if (!clash) break;
    slug = `${slug}-${i}`;
  }

  const { data: group, error: gerr } = await supa
    .from("groups")
    .insert({ name, slug, plan: "free" })
    .select("id")
    .single();
  if (gerr || !group) return NextResponse.json({ error: gerr?.message ?? "création groupe" }, { status: 500 });

  const { error: merr } = await supa.from("members").insert({
    name: member_name?.trim() || userData.user.email?.split("@")[0] || "Membre",
    user_id: userId,
    group_id: group.id,
  });
  if (merr) return NextResponse.json({ error: merr.message }, { status: 500 });

  return NextResponse.json({ group_id: group.id });
}
