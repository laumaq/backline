// Page /login — connexion email + mot de passe (Supabase Auth).
// Après connexion, résout le groupe de l'utilisateur (/api/my-group) pour
// scoper le portail sur son tenant, puis retourne à l'accueil.
"use client";

import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";
import { syncSessionToGroup } from "@/lib/auth";

export default function LoginPage() {
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const submit = async () => {
    setLoading(true);
    setError(null);
    try {
      const { error: serr } = await supabase.auth.signInWithPassword({
        email,
        password,
      });
      if (serr) throw serr;
      const my = await syncSessionToGroup();
      if (!my) {
        throw new Error(
          "Compte authentifié mais aucun groupe associé. Crée ton groupe via /signup ou demande une invitation."
        );
      }
      router.push("/");
    } catch (e) {
      setError(e instanceof Error ? e.message : "Erreur");
      setLoading(false);
    }
  };

  return (
    <main className="max-w-md mx-auto px-8 py-10">
      <h1 className="text-2xl font-semibold mb-6">Connexion</h1>
      <div className="space-y-3">
        <input
          className="w-full rounded border px-3 py-2 bg-transparent"
          type="email"
          placeholder="Email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
        />
        <input
          className="w-full rounded border px-3 py-2 bg-transparent"
          type="password"
          placeholder="Mot de passe"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
        />
        <button
          disabled={loading || !email || !password}
          onClick={submit}
          className="w-full rounded bg-blue-600 px-3 py-2 text-white hover:bg-blue-700 disabled:opacity-50"
        >
          {loading ? "Connexion…" : "Se connecter"}
        </button>
        {error && <p className="text-sm text-red-600">{error}</p>}
        <p className="text-xs text-zinc-500">
          Pas encore de compte ?{" "}
          <Link href="/signup" className="text-blue-600 hover:underline">
            Créer mon groupe
          </Link>
        </p>
      </div>
    </main>
  );
}
