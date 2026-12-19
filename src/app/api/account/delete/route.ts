// POST /api/account/delete — supprime le compte de l'utilisateur appelant
// (droit à l'effacement RGPD, aussi exigé par Google Play / App Store).
// - supprime le membre (les données liées partent en cascade via group_id)
// - si c'était le dernier membre du groupe, supprime le groupe entier
// - supprime l'utilisateur Auth
// Auth: Bearer (token de session requis).
import { NextRequest, NextResponse } from "next/server";
import { supabaseAdmin } from "@/lib/supabaseServer";
import { clientKey, rateLimit } from "@/lib/ratelimit";

export async function POST(req: NextRequest) {
  if (!rateLimit("delete-account:" + clientKey(req), 3, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }
  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (!token) return NextResponse.json({ error: "token requis" }, { status: 401 });

  const supa = supabaseAdmin();
  const { data: userData, error: uerr } = await supa.auth.getUser(token);
  if (uerr || !userData.user) {
    return NextResponse.json({ error: "utilisateur introuvable" }, { status: 401 });
  }
  const uid = userData.user.id;

  const { data: member } = await supa
    .from("members")
    .select("id, group_id")
    .eq("user_id", uid)
    .maybeSingle();

  let groupDeleted = false;
  if (member) {
    const gid = member.group_id;
    await supa.from("members").delete().eq("id", member.id);
    if (gid) {
      const { count } = await supa
        .from("members")
        .select("id", { count: "exact", head: true })
        .eq("group_id", gid);
      if ((count ?? 1) === 0) {
        // dernier membre : le groupe part avec (cascade sur toutes les tables)
        await supa.from("groups").delete().eq("id", gid);
        groupDeleted = true;
      }
    }
  }

  const { error: derr } = await supa.auth.admin.deleteUser(uid);
  if (derr) return NextResponse.json({ error: derr.message }, { status: 500 });

  return NextResponse.json({ deleted: true, group_deleted: groupDeleted });
}
