// Layout du segment [groupId] : garde d'authentification + vérification que
// l'utilisateur appartient bien à ce groupe. Splash logo pendant le check.
// - pas de session -> /login?next=/[groupId]/...
// - session mais aucun groupe -> /groups (création du premier groupe)
// - session mais pas membre de ce groupe -> /groups
"use client";

import { useEffect, useState, type ReactNode } from "react";
import Link from "next/link";
import { useParams, usePathname, useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";
import { Splash } from "@/components/Logo";

type GateState =
  | { kind: "loading" }
  | { kind: "ok" }
  | { kind: "redirect"; to: string }
  | { kind: "error"; message: string };

export default function GroupLayout({ children }: { children: ReactNode }) {
  const params = useParams<{ groupId: string }>();
  const groupId = params.groupId;
  const pathname = usePathname();
  const router = useRouter();
  const [gate, setGate] = useState<GateState>({ kind: "loading" });

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const { data } = await supabase.auth.getSession();
      if (cancelled) return;
      if (!data.session) {
        const next = encodeURIComponent(pathname ?? `/${groupId}`);
        setGate({ kind: "redirect", to: `/login?next=${next}` });
        return;
      }
      // groupes de l'utilisateur (via members.user_id + group_members)
      const token = data.session.access_token;
      const res = await fetch("/api/my-groups", {
        headers: { Authorization: `Bearer ${token}` },
      });
      if (cancelled) return;
      if (!res.ok) {
        if (res.status === 401) setGate({ kind: "redirect", to: "/groups" });
        else setGate({ kind: "error", message: `API my-groups: ${res.status} ${res.statusText}` });
        return;
      }
      const { groups } = (await res.json()) as {
        groups: { id: string }[];
      };
      if (!groups.some((g) => g.id === groupId)) {
        setGate({ kind: "redirect", to: "/groups" });
        return;
      }
      setGate({ kind: "ok" });
    })();
    return () => {
      cancelled = true;
    };
  }, [groupId, pathname]);

  useEffect(() => {
    if (gate.kind === "redirect") router.replace(gate.to);
  }, [gate, router]);

  if (gate.kind === "error") {
    return (
      <main className="max-w-lg mx-auto p-6 sm:p-10 text-center space-y-3">
        <p className="text-red-400">{gate.message}</p>
        <p className="text-sm text-zinc-500">
          Session présente mais vérification du groupe impossible. Réessaie ou reconnecte-toi.
        </p>
        <Link href="/groups" className="text-blue-600 underline">← /groups</Link>
      </main>
    );
  }
  if (gate.kind !== "ok") return <Splash />;
  return <>{children}</>;
}
