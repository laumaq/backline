// POST /api/groups — crée un NOUVEAU groupe pour l'utilisateur authentifié
// (même s'il en a déjà un), avec SON propre token : policies « self insert »
// sur groups/members + « self write » sur group_members. Fonctionne sans
// SUPABASE_SERVICE_ROLE_KEY.
// Body: { name, member_name? } -> { group_id }
import { NextRequest, NextResponse } from "next/server";
import { supabaseUser } from "@/lib/supabaseServer";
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
  if (!rateLimit("groups:" + clientKey(req), 5, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }
  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (!token) return NextResponse.json({ error: "token requis" }, { status: 401 });
  const { name: groupName, member_name } = (await req.json().catch(() => ({}))) as {
    name?: string;
    member_name?: string;
  };
  const name = groupName?.trim().slice(0, 60);
  if (!name) return NextResponse.json({ error: "name requis" }, { status: 400 });

  try {
    const supa = supabaseUser(token);
    const { data: userData, error: uerr } = await supa.auth.getUser(token);
    if (uerr || !userData.user) {
      return NextResponse.json({ error: "utilisateur introuvable" }, { status: 401 });
    }
    const userId = userData.user.id;

    // slug unique (boucle de relecture côté user ; la contrainte unique protège)
    let slug = slugify(name);
    for (let i = 2; ; i++) {
      const { data: clash } = await supa
        .from("groups")
        .select("id")
        .eq("slug", slug)
        .maybeSingle();
      if (!clash) break;
      slug = `${slug}-${i}`;
    }

    const { data: group, error: gerr } = await supa
      .from("groups")
      .insert({ name, slug, plan: "free" })
      .select("id")
      .single();
    if (gerr || !group) {
      return NextResponse.json({ error: gerr?.message ?? "création groupe" }, { status: 500 });
    }

    const { error: e1 } = await supa
      .from("group_members")
      .upsert({ group_id: group.id, user_id: userId, role: "owner" });
    if (e1) return NextResponse.json({ error: e1.message }, { status: 500 });

    // lien principal members.user_id si aucun
    const { data: existing } = await supa
      .from("members")
      .select("id")
      .eq("user_id", userId)
      .maybeSingle();
    if (!existing) {
      const { error: e2 } = await supa.from("members").insert({
        name: member_name?.trim() || userData.user.email?.split("@")[0] || "Membre",
        user_id: userId,
        group_id: group.id,
      });
      if (e2) return NextResponse.json({ error: e2.message }, { status: 500 });
    }

    return NextResponse.json({ group_id: group.id });
  } catch (e) {
    return NextResponse.json(
      { error: e instanceof Error ? e.message : "erreur serveur" },
      { status: 500 }
    );
  }
}
