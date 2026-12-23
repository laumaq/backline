// Page /signup — création de compte + groupe (tenant) en une fois.
"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import Logo from "@/components/Logo";

export default function SignupPage() {
  const { t } = useI18n();
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [groupName, setGroupName] = useState("");
  const [memberName, setMemberName] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  const submit = async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: serr } = await supabase.auth.signUp({ email, password });
      if (serr) throw serr;
      const token = data.session?.access_token;
      if (!token) throw new Error("Session absente — confirme ton email d'abord.");
      const res = await fetch("/api/onboarding", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({ group_name: groupName, member_name: memberName }),
      });
      const out = await res.json();
      if (!res.ok) throw new Error(out.error ?? "Onboarding échoué");
      router.push("/");
    } catch (e) {
      setError(e instanceof Error ? e.message : "Erreur");
      setLoading(false);
    }
  };

  return (
    <main className="max-w-md mx-auto px-8 py-16">
      <div className="flex justify-center mb-6"><Logo size={56} /></div>
      <h1 className="text-2xl font-semibold mb-6 text-center">{t("auth.signupTitle")}</h1>
      <div className="space-y-3">
        <input
          className="w-full rounded border px-3 py-2 bg-transparent"
          placeholder={t("auth.groupName")}
          value={groupName}
          onChange={(e) => setGroupName(e.target.value)}
        />
        <input
          className="w-full rounded border px-3 py-2 bg-transparent"
          placeholder={t("auth.memberName")}
          value={memberName}
          onChange={(e) => setMemberName(e.target.value)}
        />
        <input
          className="w-full rounded border px-3 py-2 bg-transparent"
          type="email" autoComplete="email"
          placeholder={t("auth.email")}
          value={email}
          onChange={(e) => setEmail(e.target.value)}
        />
        <input
          className="w-full rounded border px-3 py-2 bg-transparent"
          type="password" autoComplete="current-password"
          placeholder={t("auth.password")}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
        />
        <button
          disabled={loading || !email || !password || !groupName}
          onClick={submit}
          className="w-full rounded bg-blue-600 px-3 py-2 text-white hover:bg-blue-700 disabled:opacity-50"
        >
          {loading ? t("auth.loading") : t("auth.submitSignup")}
        </button>
        {error && <p className="text-sm text-red-600">{error}</p>}
        <p className="text-xs text-zinc-500">
          Offre gratuite : 1 groupe, 5 membres, 20 morceaux, 1 Go. Passe en Pro pour plus.
        </p>
      </div>
    </main>
  );
}
