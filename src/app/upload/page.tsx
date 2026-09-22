// \src\app\upload\page.tsx

"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";

export default function UploadPage() {
  const router = useRouter();
  const [title, setTitle] = useState("");
  const [date, setDate] = useState("");
  const [file, setFile] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const upload = async () => {
    if (!file || !title || !date) {
      setError("Titre, date et fichier audio requis.");
      return;
    }
    setBusy(true);
    setError(null);

    // Nom de fichier unique : titre + date + nom original
    const path = `${title} - ${date} - ${file.name}`;

    const { error: upErr } = await supabase.storage
      .from("tracks")
      .upload(path, file);
    if (upErr) { setError(upErr.message); setBusy(false); return; }

    const { error: dbErr } = await supabase.from("tracks").insert({
      title,
      recording_date: date,
      file_url: path,
    });
    if (dbErr) { setError(dbErr.message); setBusy(false); return; }

    setBusy(false);
    router.push("/");
  };

  return (
    <main className="max-w-xl mx-auto p-8 space-y-4">
      <h1 className="text-2xl font-bold">Nouvelle version</h1>

      <div>
        <label className="block text-sm font-medium">Titre du morceau</label>
        <input
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          className="mt-1 w-full rounded border p-2"
          placeholder="ex. Corbo-rageux"
        />
      </div>

      <div>
        <label className="block text-sm font-medium">Date d&apos;enregistrement</label>
        <input
          type="date"
          value={date}
          onChange={(e) => setDate(e.target.value)}
          className="mt-1 w-full rounded border p-2"
        />
      </div>

      <div>
        <label className="block text-sm font-medium">Fichier audio</label>
        <input
          type="file"
          accept="audio/*"
          onChange={(e) => setFile(e.target.files?.[0] ?? null)}
          className="mt-1 w-full"
        />
      </div>

      {error && <p className="text-red-600">{error}</p>}

      <button
        onClick={upload}
        disabled={busy}
        className="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50"
      >
        {busy ? "Envoi…" : "Uploader"}
      </button>
    </main>
  );
}