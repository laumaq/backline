// GET /api/my-groups — groupes auxquels appartient l'utilisateur Auth courant
// (via group_members + members.user_id), avec le group_id « principal » et
// l'uid pour le diagnostic « compte non lié ».
import { NextRequest, NextResponse } from "next/server";
import { supabaseAdmin } from "@/lib/supabaseServer";

export async function GET(req: NextRequest) {
  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (!token) return NextResponse.json({ error: "token requis" }, { status: 401 });
  const supa = supabaseAdmin();
  const { data: userData, error: uerr } = await supa.auth.getUser(token);
  if (uerr || !userData.user) {
    return NextResponse.json({ error: "utilisateur introuvable" }, { status: 401 });
  }
  const userId = userData.user.id;

  const { data: memberships } = await supa
    .from("group_members")
    .select("group_id, role")
    .eq("user_id", userId);
  const { data: memberRow } = await supa
    .from("members")
    .select("id, group_id")
    .eq("user_id", userId)
    .maybeSingle();

  const ids = new Set<string>([
    ...(memberships ?? []).map((m) => m.group_id as string),
    ...(memberRow?.group_id ? [memberRow.group_id as string] : []),
  ]);
  let groups: { id: string; name: string; slug: string | null; plan: string }[] = [];
  if (ids.size > 0) {
    const { data } = await supa
      .from("groups")
      .select("id, name, slug, plan")
      .in("id", [...ids])
      .is("deleted_at", null);
    groups = (data ?? []) as typeof groups;
  }
  return NextResponse.json({
    user_id: userId,
    member: memberRow ?? null,
    groups,
  });
}
