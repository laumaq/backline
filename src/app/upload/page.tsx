// src/app/upload/page.tsx

"use client";

import { useEffect, useRef, useState } from "react";
import { useRouter } from "next/navigation";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { slugify } from "@/lib/format";
import { TrackSection, TRACK_STATUSES } from "@/lib/types";
import { withSectionColors } from "@/lib/structure";

const MAX_SIZE_MB = 200;

type LatestVersion = {
  id: string;
  recording_date: string;
  version_label: string | null;
  tempo_bpm: number | null;
  offset_sec: number | null;
  beats_per_bar: number | null;
  structure: TrackSection[] | null;
};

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
  const [latestVersion, setLatestVersion] = useState<LatestVersion | null>(null);
  const [importStructure, setImportStructure] = useState(true);
  const [structureLookupError, setStructureLookupError] = useState<string | null>(null);
  const [structureLookupPending, setStructureLookupPending] = useState(false);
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

  useEffect(() => {
    let cancelled = false;
    const selectedTitle = title.trim();
    if (!selectedTitle) return;

    supabase
      .from("tracks")
      .select("id, recording_date, version_label, tempo_bpm, offset_sec, beats_per_bar, structure")
      .eq("title", selectedTitle)
      .order("recording_date", { ascending: false })
      .limit(1)
      .maybeSingle()
      .then(({ data, error }) => {
        if (cancelled) return;
        if (error) {
          setStructureLookupError(error.message);
          setLatestVersion(null);
          setStructureLookupPending(false);
          return;
        }
        setStructureLookupError(null);
        const latest = data as LatestVersion | null;
        setLatestVersion(latest);
        setImportStructure(Boolean(latest?.structure?.length));
        setStructureLookupPending(false);
      });

    return () => {
      cancelled = true;
    };
  }, [title]);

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
      tempo_bpm: tempo.trim()
        ? Number(tempo)
        : importStructure
          ? latestVersion?.tempo_bpm ?? null
          : null,
      offset_sec: importStructure ? latestVersion?.offset_sec ?? 0 : 0,
      beats_per_bar: importStructure ? latestVersion?.beats_per_bar ?? 4 : 4,
      structure: importStructure
        ? withSectionColors(latestVersion?.structure ?? [])
        : [],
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
          onChange={(e) => {
            const value = e.target.value;
            setTitle(value);
            setLatestVersion(null);
            setStructureLookupError(null);
            setImportStructure(true);
            if (!value.trim()) {
              setStructureLookupPending(false);
            } else {
              setStructureLookupPending(true);
            }
          }}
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

      {latestVersion?.structure?.length ? (
        <div className="rounded border border-indigo-200 bg-indigo-50 p-3 text-sm dark:border-indigo-900 dark:bg-indigo-950">
          <label className="flex items-start gap-2">
            <input
              type="checkbox"
              checked={importStructure}
              onChange={(e) => setImportStructure(e.target.checked)}
              className="mt-1"
            />
            <span>
              <span className="font-medium">Importer la structure de la dernière version</span>
              <span className="block text-xs text-zinc-600 dark:text-zinc-300">
                {new Date(`${latestVersion.recording_date}T00:00:00`).toLocaleDateString("fr-BE")}
                {latestVersion.version_label ? ` · ${latestVersion.version_label}` : ""}
                {" — "}
                {latestVersion.structure.length} sections, avec leurs couleurs et le tempo/métrique.
              </span>
            </span>
          </label>
        </div>
      ) : structureLookupError ? (
        <p className="text-sm text-red-600" role="alert">
          Impossible de vérifier la structure de la dernière version : {structureLookupError}
        </p>
      ) : structureLookupPending ? (
        <p className="text-xs text-zinc-500">Vérification de la dernière version…</p>
      ) : null}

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
          Tempo en BPM (optionnel — hérité de la dernière version si la structure est importée)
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
          disabled={busy || structureLookupPending || !file || !title || !date}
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
