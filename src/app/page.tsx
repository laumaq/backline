// Page racine / — landing publique de Backline, esthétique alignée sur l'app
// (fond sombre chaud #0D0B09, accent ambre). Si une session Auth existe, le CTA
// mène au sélecteur de groupes (/groups) ; sinon vers /signup et /login.
"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { supabase } from "@/lib/supabase";
import { useI18n } from "@/lib/i18n";
import Logo from "@/components/Logo";

const FEATURES = [
  { icon: "🎵", key: "nav.tracks" },
  { icon: "📋", key: "nav.setlists" },
  { icon: "📅", key: "nav.planning" },
  { icon: "💬", key: "nav.chat" },
  { icon: "🎚", key: "nav.finances" },
  { icon: "🎼", key: "nav.partitions" },
] as const;

export default function LandingPage() {
  const { t } = useI18n();
  const [loggedIn, setLoggedIn] = useState<boolean | null>(null);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setLoggedIn(!!data.session));
    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange((_e, session) => setLoggedIn(!!session));
    return () => subscription.unsubscribe();
  }, []);

  return (
    <main className="min-h-screen bg-[#0d0b09] text-[#f4efe7]">
      {/* halo ambre en haut */}
      <div
        aria-hidden
        className="pointer-events-none absolute inset-x-0 top-0 h-96 opacity-25"
        style={{
          background:
            "radial-gradient(60% 100% at 50% 0%, #ffb22455 0%, transparent 70%)",
        }}
      />
      <section className="relative max-w-3xl mx-auto px-8 pt-28 pb-20 text-center">
        <div className="flex justify-center mb-8">
          <Logo size={96} className="drop-shadow-[0_8px_24px_rgba(255,178,36,0.35)]" />
        </div>
        <h1 className="text-4xl sm:text-6xl font-bold mb-6 tracking-tight">
          <span className="bg-gradient-to-r from-[#ffc94d] to-[#ff8a3d] bg-clip-text text-transparent">
            {t("landing.heroTitle")}
          </span>
        </h1>
        <p className="text-lg text-[#b9b0a2] mb-10 max-w-2xl mx-auto leading-relaxed">
          {t("landing.heroSub")}
        </p>
        <div className="flex justify-center gap-3 flex-wrap">
          {loggedIn ? (
            <Link
              href="/groups"
              className="rounded-xl bg-[#ffb224] px-7 py-3 font-semibold text-[#231803] hover:bg-[#ff8a3d] transition-colors shadow-lg shadow-orange-950/40"
            >
              {t("landing.ctaOpen")}
            </Link>
          ) : (
            <>
              <Link
                href="/signup"
                className="rounded-xl bg-[#ffb224] px-7 py-3 font-semibold text-[#231803] hover:bg-[#ff8a3d] transition-colors shadow-lg shadow-orange-950/40"
              >
                {t("landing.ctaSignup")}
              </Link>
              <Link
                href="/login"
                className="rounded-xl border border-[#3b342c] bg-[#1e1a16] px-7 py-3 font-semibold hover:bg-[#282320] transition-colors"
              >
                {t("landing.ctaLogin")}
              </Link>
            </>
          )}
        </div>
      </section>

      <section className="relative max-w-5xl mx-auto px-8 pb-24">
        <h2 className="text-xl font-semibold text-center mb-10 text-[#f4efe7]">
          {t("landing.featuresTitle")}
        </h2>
        <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
          {FEATURES.map((f) => (
            <div
              key={f.key}
              className="rounded-2xl border border-[#2a2521] bg-[#161310] p-6 hover:border-[#ffb224] hover:bg-[#1e1a16] transition-colors"
            >
              <span className="text-2xl">{f.icon}</span>
              <p className="mt-3 font-medium">{t(f.key)}</p>
            </div>
          ))}
        </div>
      </section>

      <footer className="relative border-t border-[#2a2521] py-8 text-center text-sm text-[#8a8177]">
        {t("landing.footer")}
      </footer>
    </main>
  );
}
