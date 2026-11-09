// src/app/upload/page.tsx

"use client";

import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { slugify } from "@/lib/format";
import { TRACK_STATUSES } from "@/lib/types";

const MAX_SIZE_MB = 200;

export default function UploadPage() {
  const router = useRouter();
  const [title, setTitle] = useState("");
  const [date, setDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [versionLabel, setVersionLabel] = useState("");
  const [tempo, setTempo] = useState("");
  const [status, setStatus] = useState("draft");
  const [file, setFile] = useState<File | null>(null);
  const [durationSec, setDurationSec] = useState<number | null>(null);
  const [titles, setTitles] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(0);
  const [dragOver, setDragOver] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    supabase
      .from("tracks")
      .select("title")
      .then(({ data }) => {
        if (data) setTitles([...new Set(data.map((t) => t.title))].sort());
      });
  }, []);

  const pickFile = (f: File | null) => {
    if (!f) return;
    if (!f.type.startsWith("audio/")) {
      setError("Le fichier doit être un fichier audio.");
      return;
    }
    if (f.size > MAX_SIZE_MB * 1024 * 1024) {
      setError(`Fichier trop volumineux (max ${MAX_SIZE_MB} Mo).`);
      return;
    }
    setError(null);
    setFile(f);
    setDurationSec(null);
    const url = URL.createObjectURL(f);
    const audio = new Audio(url);
    audio.onloadedmetadata = () => {
      setDurationSec(audio.duration);
      URL.revokeObjectURL(url);
    };
  };

  const upload = async () => {
    if (!file || !title || !date) {
      setError("Titre, date et fichier audio requis.");
      return;
    }
    setBusy(true);
    setError(null);
    setProgress(0);

    const path = `${slugify(title)}/${crypto.randomUUID()}-${slugify(file.name)}`;

    const xhr = new XMLHttpRequest();
    const { data: signed } = await supabase.storage
      .from("tracks")
      .createSignedUploadUrl(path);

    if (!signed?.signedUrl) {
      setError("Impossible de préparer l'upload (bucket privé non configuré ?).");
      setBusy(false);
      return;
    }

    await new Promise<void>((resolve, reject) => {
      xhr.open("PUT", signed.signedUrl);
      xhr.setRequestHeader("Content-Type", file.type || "application/octet-stream");
      xhr.upload.onprogress = (e) => {
        if (e.lengthComputable) setProgress(Math.round((e.loaded / e.total) * 100));
      };
      xhr.onload = () => (xhr.status >= 200 && xhr.status < 300 ? resolve() : reject(new Error(`HTTP ${xhr.status}`)));
      xhr.onerror = () => reject(new Error("Erreur réseau pendant l'upload."));
      xhr.send(file);
    }).catch((e: Error) => {
      setError(e.message);
      setBusy(false);
      return;
    });

    if (xhr.status < 200 || xhr.status >= 300) return;
    setProgress(100);

    const { error: dbErr } = await supabase.from("tracks").insert({
      title,
      recording_date: date,
      file_url: path,
      status,
      version_label: versionLabel.trim() || null,
      duration: durationSec && Number.isFinite(durationSec) ? durationSec : null,
      tempo_bpm: tempo.trim() ? Number(tempo) : null,
    });
    if (dbErr) {
      setError(dbErr.message);
      setBusy(false);
      return;
    }

    setBusy(false);
    router.push("/");
  };

  return (
    <main className="max-w-xl mx-auto p-8 space-y-4">
      <h1 className="text-2xl font-bold">Nouvelle version</h1>

      <div>
        <label className="block text-sm font-medium" htmlFor="title">
          Titre du morceau
        </label>
        <input
          id="title"
          list="existing-titles"
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          className="mt-1 w-full rounded border p-2"
          placeholder="ex. Corbo-rageux"
        />
        <datalist id="existing-titles">
          {titles.map((t) => (
            <option key={t} value={t} />
          ))}
        </datalist>
        <p className="mt-1 text-xs text-zinc-500">
          Choisis un titre existant pour ajouter une version du même morceau.
        </p>
      </div>

      <div className="grid grid-cols-2 gap-4">
        <div>
          <label className="block text-sm font-medium" htmlFor="date">
            Date d&apos;enregistrement
          </label>
          <input
            id="date"
            type="date"
            value={date}
            onChange={(e) => setDate(e.target.value)}
            className="mt-1 w-full rounded border p-2"
          />
        </div>
        <div>
          <label className="block text-sm font-medium" htmlFor="version">
            Libellé de version (optionnel)
          </label>
          <input
            id="version"
            value={versionLabel}
            onChange={(e) => setVersionLabel(e.target.value)}
            className="mt-1 w-full rounded border p-2"
            placeholder="ex. v2, mix, démo"
          />
        </div>
      </div>

      <div>
        <label className="block text-sm font-medium" htmlFor="tempo">
          Tempo en BPM (optionnel — ou détectable plus tard sur la page du morceau)
        </label>
        <input
          id="tempo"
          type="number"
          min="30"
          max="300"
          step="0.1"
          value={tempo}
          onChange={(e) => setTempo(e.target.value)}
          className="mt-1 w-full rounded border p-2"
          placeholder="ex. 120"
        />
      </div>

      <div>
        <label className="block text-sm font-medium" htmlFor="status">
          Statut
        </label>
        <select
          id="status"
          value={status}
          onChange={(e) => setStatus(e.target.value)}
          className="mt-1 w-full rounded border p-2 bg-white dark:bg-zinc-900"
        >
          {TRACK_STATUSES.map((s) => (
            <option key={s.value} value={s.value}>
              {s.label}
            </option>
          ))}
        </select>
      </div>

      <div>
        <label className="block text-sm font-medium">Fichier audio</label>
        <div
          role="button"
          tabIndex={0}
          onClick={() => fileInputRef.current?.click()}
          onKeyDown={(e) => {
            if (e.key === "Enter" || e.key === " ") fileInputRef.current?.click();
          }}
          onDragOver={(e) => {
            e.preventDefault();
            setDragOver(true);
          }}
          onDragLeave={() => setDragOver(false)}
          onDrop={(e) => {
            e.preventDefault();
            setDragOver(false);
            pickFile(e.dataTransfer.files?.[0] ?? null);
          }}
          className={`mt-1 flex cursor-pointer flex-col items-center justify-center rounded-lg border-2 border-dashed p-6 text-sm ${
            dragOver
              ? "border-blue-500 bg-blue-50 dark:bg-blue-950"
              : "border-zinc-300 hover:border-zinc-400 dark:border-zinc-700"
          }`}
        >
          {file ? (
            <>
              <span className="font-medium">{file.name}</span>
              <span className="text-xs text-zinc-500">
                {(file.size / 1024 / 1024).toFixed(1)} Mo
                {durationSec ? ` · ${Math.round(durationSec / 60)}:${String(Math.round(durationSec % 60)).padStart(2, "0")}` : ""}
              </span>
              <span className="mt-1 text-xs text-blue-600 underline">
                Changer de fichier
              </span>
            </>
          ) : (
            <>
              <span>Glisse un fichier audio ici</span>
              <span className="text-xs text-zinc-500">ou clique pour parcourir (max {MAX_SIZE_MB} Mo)</span>
            </>
          )}
        </div>
        <input
          ref={fileInputRef}
          type="file"
          accept="audio/*"
          className="hidden"
          onChange={(e) => pickFile(e.target.files?.[0] ?? null)}
        />
      </div>

      {busy && (
        <div className="space-y-1">
          <div className="h-2 w-full overflow-hidden rounded bg-zinc-200 dark:bg-zinc-800">
            <div
              className="h-full bg-blue-600 transition-all"
              style={{ width: `${progress}%` }}
            />
          </div>
          <p className="text-xs text-zinc-500">Envoi… {progress}%</p>
        </div>
      )}

      {error && <p className="text-red-600">{error}</p>}

      <div className="flex gap-3">
        <button
          onClick={upload}
          disabled={busy || !file || !title || !date}
          className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
        >
          {busy ? "Envoi…" : "Uploader"}
        </button>
        <Link href="/" className="rounded border px-4 py-2 text-sm">
          Annuler
        </Link>
      </div>
    </main>
  );
}
