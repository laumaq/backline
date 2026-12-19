// POST /api/upload/signed — délivre une URL d'upload signée UNIQUEMENT si
// la politique d'upload est respectée (type de fichier, taille max, quota
// du plan du groupe). C'est la barrière anti "cloud générique".
// Body: { bucket, path, fileName, contentType, sizeBytes }
// Auth: Bearer (user) ou anon (portail historique -> groupe par défaut).
import { NextRequest, NextResponse } from "next/server";
import { supabaseAdmin } from "@/lib/supabaseServer";
import { GROUP_ID } from "@/lib/group";
import { checkUpload } from "@/lib/uploadPolicy";
import { clientKey, rateLimit } from "@/lib/ratelimit";

export async function POST(req: NextRequest) {
  if (!rateLimit("upload:" + clientKey(req), 20, 60_000)) {
    return NextResponse.json({ error: "trop de requêtes" }, { status: 429 });
  }

  const body = (await req.json().catch(() => ({}))) as {
    bucket?: string;
    path?: string;
    fileName?: string;
    contentType?: string;
    sizeBytes?: number;
  };
  const { bucket, path, fileName, contentType, sizeBytes } = body;
  if (!bucket || !path || !fileName || !sizeBytes) {
    return NextResponse.json({ error: "bucket, path, fileName, sizeBytes requis" }, { status: 400 });
  }
  // le chemin demandé doit rester dans le bucket (pas de traversal)
  if (path.includes("..") || path.startsWith("/")) {
    return NextResponse.json({ error: "chemin invalide" }, { status: 400 });
  }

  const supa = supabaseAdmin();

  // groupe cible : celui de l'utilisateur authentifié, sinon groupe par défaut
  let groupId = GROUP_ID;
  const token = req.headers.get("authorization")?.replace(/^Bearer /i, "");
  if (token) {
    const { data: userData } = await supa.auth.getUser(token);
    const uid = userData.user?.id;
    if (uid) {
      const { data: member } = await supa
        .from("members")
        .select("group_id")
        .eq("user_id", uid)
        .maybeSingle();
      if (member?.group_id) groupId = member.group_id;
    }
  }

  const { data: group } = await supa
    .from("groups")
    .select("plan, storage_bytes")
    .eq("id", groupId)
    .single();
  if (!group) return NextResponse.json({ error: "groupe introuvable" }, { status: 404 });

  const check = checkUpload({
    bucket,
    fileName,
    contentType: contentType ?? "application/octet-stream",
    sizeBytes,
    plan: group.plan ?? "free",
    usedBytes: group.storage_bytes ?? 0,
  });
  if (!check.ok) {
    return NextResponse.json({ error: check.reason }, { status: check.status });
  }

  const { data: signed, error } = await supa.storage
    .from(bucket)
    .createSignedUploadUrl(path);
  if (error || !signed?.signedUrl) {
    return NextResponse.json({ error: "signature indisponible" }, { status: 500 });
  }
  return NextResponse.json({ signedUrl: signed.signedUrl, token: signed.token, path });
}
