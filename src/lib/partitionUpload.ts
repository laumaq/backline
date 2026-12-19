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

  const { data: signed } = await supabase.storage
    .from("partitions")
    .createSignedUploadUrl(path);
  if (!signed?.signedUrl) {
    return "Impossible de préparer l'upload (bucket partitions non configuré ?).";
  }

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
