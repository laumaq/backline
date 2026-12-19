// Cron de vidange (appelé par pg_cron via pg_net, ou manuellement).
// Purge les fichiers storage des groupes supprimés (deleted_at), puis
// laisse hard_delete_old_groups (SQL) supprimer le groupe 30 jours après.
// Protégé par CRON_SECRET (header Authorization: Bearer).
import { NextRequest, NextResponse } from "next/server";
import { supabaseAdmin } from "@/lib/supabaseServer";

export async function POST(req: NextRequest) {
  const secret = process.env.CRON_SECRET;
  if (!secret && process.env.NODE_ENV === "production") {
    return NextResponse.json({ error: "CRON_SECRET non configuré" }, { status: 500 });
  }
  if (secret && req.headers.get("authorization") !== `Bearer ${secret}`) {
    return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  }

  const supa = supabaseAdmin();
  const { data: groups, error } = await supa
    .from("groups")
    .select("id")
    .not("deleted_at", "is", null);
  if (error) return NextResponse.json({ error: error.message }, { status: 500 });

  let purged = 0;
  for (const g of groups ?? []) {
    // fichiers des morceaux et partitions du groupe
    const { data: files } = await supa
      .from("tracks")
      .select("file_url")
      .eq("group_id", g.id)
      .not("file_url", "is", null);
    const paths = (files ?? []).map((f) => f.file_url).filter(Boolean);
    if (paths.length) {
      await supa.storage.from("tracks").remove(paths);
      purged += paths.length;
    }
    const { data: parts } = await supa
      .from("partitions")
      .select("file_url")
      .eq("group_id", g.id);
    const ppaths = (parts ?? []).map((p) => p.file_url).filter(Boolean);
    if (ppaths.length) {
      await supa.storage.from("partitions").remove(ppaths);
      purged += ppaths.length;
    }
  }

  return NextResponse.json({ groups: groups?.length ?? 0, files_purged: purged });
}
