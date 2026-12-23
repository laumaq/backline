// Page /login — connexion email/mot de passe (Supabase Auth).
// Le paramètre `next` (chemin interne) redirige après connexion, ex. /forum.
"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import Logo from "@/components/Logo";

export default function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ next?: string }>;
}) {
  const { t } = useI18n();
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [next, setNext] = useState("/");
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    searchParams.then((sp) => {
      const n = sp.next ?? "/";
      // n'accepte que des chemins internes (pas de redirection externe)
      setNext(n.startsWith("/") && !n.startsWith("//") ? n : "/");
    });
  }, [searchParams]);

  const submit = async () => {
    setLoading(true);
    setError(null);
    const { error: serr } = await supabase.auth.signInWithPassword({ email, password });
    if (serr) {
      setError(serr.message);
      setLoading(false);
    } else {
      router.push(next === "/" ? "/groups" : next);
    }
  };

  return (
    <main className="max-w-md mx-auto px-8 py-16">
      <div className="flex justify-center mb-6"><Logo size={56} /></div>
      <h1 className="text-2xl font-semibold mb-6 text-center">{t("auth.loginTitle")}</h1>
      <div className="space-y-3">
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
          onKeyDown={(e) => e.key === "Enter" && submit()}
        />
        <button
          disabled={loading || !email || !password}
          onClick={submit}
          className="w-full rounded bg-blue-600 px-3 py-2 text-white hover:bg-blue-700 disabled:opacity-50"
        >
          {loading ? t("auth.loading") : t("auth.submitLogin")}
        </button>
        {error && <p className="text-sm text-red-600">{error}</p>}
        <p className="text-xs text-zinc-500">
          {t("auth.toSignup")}{" "}
          <Link href="/signup" className="underline">
            {t("auth.signupTitle")}
          </Link>
        </p>
      </div>
    </main>
  );
}
