// ---------------------------------------------------------------------------
// Upload d'un fichier audio vers le bucket privé "tracks" (URL signée) puis
// insertion de la ligne dans la table "tracks". Partagé par /upload et
// /record.
// ---------------------------------------------------------------------------

import { from, groupPayload } from "@/lib/group";
import { supabase } from "./supabase.ts";
import { slugify } from "./format.ts";
import type { TrackSection } from "./types.ts";

export type TrackUploadMeta = {
  file: Blob;
  fileName: string;
  contentType: string;
  title: string;
  recordingDate: string;
  status: string;
  versionLabel?: string | null;
  duration?: number | null;
  tempoBpm?: number | null;
  offsetSec?: number | null;
  beatsPerBar?: number | null;
  structure?: TrackSection[] | null;
};

export async function uploadTrack(
  meta: TrackUploadMeta,
  onProgress?: (pct: number) => void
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
      bucket: "tracks",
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
    xhr.upload.onprogress = (e) => {
      if (e.lengthComputable) onProgress?.(Math.round((e.loaded / e.total) * 100));
    };
    xhr.onload = () => resolve(xhr.status >= 200 && xhr.status < 300);
    xhr.onerror = () => resolve(false);
    xhr.send(meta.file);
  });
  if (!sent) return `Échec de l'envoi du fichier (HTTP ${xhr.status}).`;
  onProgress?.(100);

  const { error: dbErr } = await from("tracks").insert(groupPayload("tracks", {
    title: meta.title,
    recording_date: meta.recordingDate,
    file_url: path,
    status: meta.status,
    version_label: meta.versionLabel?.trim() || null,
    duration: meta.duration && Number.isFinite(meta.duration) ? meta.duration : null,
    tempo_bpm: meta.tempoBpm ?? null,
    offset_sec: meta.offsetSec ?? 0,
    beats_per_bar: meta.beatsPerBar ?? 4,
    structure: meta.structure ?? [],
    size_bytes: meta.file.size,
  }));
  if (dbErr) return dbErr.message;
  return null;
}
