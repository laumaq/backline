// Politique d'upload (pure, testable) : quotas de stockage par plan et
// listes blanches de types de fichiers par bucket. Objectif : empêcher
// l'usage de Backline comme cloud de stockage générique.

export const QUOTA_BYTES: Record<string, number> = {
  free: 1 * 1024 * 1024 * 1024, // 1 Go
  pro: 20 * 1024 * 1024 * 1024, // 20 Go
};

export const MAX_FILE_BYTES: Record<string, number> = {
  tracks: 200 * 1024 * 1024, // 200 Mo par morceau
  partitions: 30 * 1024 * 1024, // 30 Mo par partition
};

const AUDIO_EXT = ["wav", "mp3", "ogg", "oga", "flac", "m4a", "aac", "opus", "webm", "aiff", "aif"];
const AUDIO_MIME = [
  "audio/", "video/webm", "application/ogg", "application/octet-stream",
];

const PARTITION_EXT = ["pdf", "png", "jpg", "jpeg", "webp", "gp3", "gp4", "gp5", "gpx", "gp", "ptb"];
const PARTITION_MIME = [
  "application/pdf",
  "image/",
  "application/octet-stream", // GuitarPro & co souvent en octet-stream
];

export type Bucket = "tracks" | "partitions";

export type UploadCheck =
  | { ok: true }
  | { ok: false; reason: string; status: number };

function extOf(fileName: string): string {
  const i = fileName.lastIndexOf(".");
  return i >= 0 ? fileName.slice(i + 1).toLowerCase() : "";
}

/**
 * Vérifie qu'un upload est autorisé :
 * - bucket connu, extension et content-type dans la liste blanche
 * - taille max par fichier respectée
 * - quota du plan non dépassé (usedBytes + sizeBytes <= quota)
 */
export function checkUpload(args: {
  bucket: string;
  fileName: string;
  contentType: string;
  sizeBytes: number;
  plan: string;
  usedBytes: number;
}): UploadCheck {
  const { bucket, fileName, contentType, sizeBytes, plan, usedBytes } = args;

  if (bucket !== "tracks" && bucket !== "partitions") {
    return { ok: false, reason: "bucket inconnu", status: 400 };
  }
  if (!Number.isFinite(sizeBytes) || sizeBytes <= 0) {
    return { ok: false, reason: "taille invalide", status: 400 };
  }
  const maxFile = MAX_FILE_BYTES[bucket];
  if (sizeBytes > maxFile) {
    return {
      ok: false,
      reason: `fichier trop volumineux (max ${Math.round(maxFile / 1024 / 1024)} Mo)`,
      status: 413,
    };
  }

  const ext = extOf(fileName);
  const mime = (contentType || "").toLowerCase();
  const okExt =
    bucket === "tracks" ? AUDIO_EXT.includes(ext) : PARTITION_EXT.includes(ext);
  const okMime =
    bucket === "tracks"
      ? AUDIO_MIME.some((m) => (m.endsWith("/") ? mime.startsWith(m) : mime === m))
      : PARTITION_MIME.some((m) => (m.endsWith("/") ? mime.startsWith(m) : mime === m));
  // octet-stream autorisé seulement si l'extension est connue (GuitarPro)
  const octetOk = mime === "application/octet-stream" && okExt;
  if (!okExt || (!okMime && !octetOk)) {
    return {
      ok: false,
      reason: `type de fichier non autorisé pour « ${bucket} » (.${ext || "?"})`,
      status: 415,
    };
  }

  const quota = QUOTA_BYTES[plan] ?? QUOTA_BYTES.free;
  if (usedBytes + sizeBytes > quota) {
    return {
      ok: false,
      reason: `quota de stockage dépassé (${plan === "pro" ? "20 Go" : "1 Go"}) — passe en Pro sur /pricing`,
      status: 413,
    };
  }
  return { ok: true };
}
