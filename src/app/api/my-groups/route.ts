// GET /api/my-groups — groupes de l'utilisateur Auth courant, lu avec SON
// propre token (RLS « self read »), donc sans SUPABASE_SERVICE_ROLE_KEY.
// Renvoie aussi member + user_id pour le diagnostic « compte non lié ».
import { NextRequest, NextResponse } from "next/server";
import { supabaseUser } from "@/lib/supabaseServer";

export async function GET(req: NextRequest) {
  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (!token) return NextResponse.json({ error: "token requis" }, { status: 401 });
  try {
    const supa = supabaseUser(token);
    const { data: userData, error: uerr } = await supa.auth.getUser(token);
    if (uerr || !userData.user) {
      return NextResponse.json({ error: "utilisateur introuvable" }, { status: 401 });
    }
    const userId = userData.user.id;

    const { data: memberships, error: e1 } = await supa
      .from("group_members")
      .select("group_id, role")
      .eq("user_id", userId);
    if (e1) return NextResponse.json({ error: e1.message }, { status: 500 });
    const { data: memberRow, error: e2 } = await supa
      .from("members")
      .select("id, group_id")
      .eq("user_id", userId)
      .maybeSingle();
    if (e2) return NextResponse.json({ error: e2.message }, { status: 500 });

    const ids = new Set<string>([
      ...(memberships ?? []).map((m) => m.group_id as string),
      ...(memberRow?.group_id ? [memberRow.group_id as string] : []),
    ]);
    let groups: { id: string; name: string; slug: string | null; plan: string }[] = [];
    if (ids.size > 0) {
      const { data, error: e3 } = await supa
        .from("groups")
        .select("id, name, slug, plan")
        .in("id", [...ids]);
      if (e3) return NextResponse.json({ error: e3.message }, { status: 500 });
      groups = (data ?? []) as typeof groups;
    }
    return NextResponse.json({ user_id: userId, member: memberRow ?? null, groups });
  } catch (e) {
    return NextResponse.json(
      { error: e instanceof Error ? e.message : "erreur serveur" },
      { status: 500 }
    );
  }
}
