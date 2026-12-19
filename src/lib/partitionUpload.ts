// ---------------------------------------------------------------------------
// Upload d'une partition (PDF/image) vers le bucket privé "partitions"
// (URL signée) puis insertion dans la table "partitions".
// trackId null = partition sans audio.
// ---------------------------------------------------------------------------

import { from, groupPayload } from "@/lib/group";
import { supabase } from "./supabase.ts";
import { slugify } from "./format.ts";

export type PartitionUploadMeta = {
  file: Blob;
  fileName: string;
  contentType: string;
  title: string;
  trackId: string | null;
  tags: string[];
  uploadedBy: string | null;
};

export async function uploadPartition(
  meta: PartitionUploadMeta
): Promise<string | null> {
  const path = `${slugify(meta.title)}/${crypto.randomUUID()}-${slugify(meta.fileName)}`;

  // Barrière serveur : type de fichier + taille + quota vérifiés avant signature
  const { data: sessionData } = await supabase.auth.getSession();
  const signRes = await fetch("/api/upload/signed", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      ...(sessionData.session?.access_token
        ? { Authorization: `Bearer ${sessionData.session.access_token}` }
        : {}),
    },
    body: JSON.stringify({
      bucket: "partitions",
      path,
      fileName: meta.fileName,
      contentType: meta.contentType || "application/octet-stream",
      sizeBytes: meta.file.size,
    }),
  });
  const signBody = await signRes.json();
  if (!signRes.ok || !signBody.signedUrl) {
    return signBody.error ?? "Upload refusé (type, taille ou quota).";
  }
  const signed = { signedUrl: signBody.signedUrl };

  const xhr = new XMLHttpRequest();
  const sent: boolean = await new Promise((resolve) => {
    xhr.open("PUT", signed.signedUrl);
    xhr.setRequestHeader("Content-Type", meta.contentType || "application/octet-stream");
    xhr.onload = () => resolve(xhr.status >= 200 && xhr.status < 300);
    xhr.onerror = () => resolve(false);
    xhr.send(meta.file);
  });
  if (!sent) return `Échec de l'envoi du fichier (HTTP ${xhr.status}).`;

  const { error: dbErr } = await from("partitions").insert(groupPayload("partitions", {
    track_id: meta.trackId,
    title: meta.title,
    file_url: path,
    tags: meta.tags,
    uploaded_by: meta.uploadedBy,
    size_bytes: meta.file.size,
  }));
  if (dbErr) return dbErr.message;
  return null;
}

/** URL signée (1 h) de lecture d'une partition. */
export async function partitionSignedUrl(fileUrl: string): Promise<string> {
  const { data, error } = await supabase.storage
    .from("partitions")
    .createSignedUrl(fileUrl, 60 * 60);
  if (!error && data?.signedUrl) return data.signedUrl;
  return supabase.storage.from("partitions").getPublicUrl(fileUrl).data.publicUrl;
}
