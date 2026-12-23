// GET /api/my-group — résout le groupe et le membre de l'utilisateur
// authentifié (token Bearer). Utilisé après login pour scoper le portail
// web sur le tenant de l'utilisateur. 404 si l'utilisateur n'a pas de
// membre associé (passer par /signup ou l'invitation du groupe).
import { NextRequest, NextResponse } from "next/server";
import { supabaseAdmin } from "@/lib/supabaseServer";
import { clientKey, rateLimit } from "@/lib/ratelimit";

export async function GET(req: NextRequest) {
  if (!rateLimit("my-group:" + clientKey(req), 30, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }

  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (!token) {
    return NextResponse.json({ error: "token requis" }, { status: 401 });
  }

  const supa = supabaseAdmin();
  const { data: userData, error: uerr } = await supa.auth.getUser(token);
  if (uerr || !userData.user) {
    return NextResponse.json({ error: "utilisateur introuvable" }, { status: 401 });
  }

  const { data: member, error: merr } = await supa
    .from("members")
    .select("id, group_id, name")
    .eq("user_id", userData.user.id)
    .maybeSingle();
  if (merr) {
    return NextResponse.json({ error: merr.message }, { status: 500 });
  }
  if (!member?.group_id) {
    return NextResponse.json({ error: "aucun groupe associé" }, { status: 404 });
  }

  return NextResponse.json({
    group_id: member.group_id,
    member_id: member.id,
    member_name: member.name,
  });
}
