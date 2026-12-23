// Forum communautaire : catégories de sujets et identité du compte connecté.
// L'écriture (sujet, réponse, vote) exige un compte : les policies RLS de
// supabase/community.sql filtrent la lecture, ce hook fournit l'auteur.
"use client";

import { useEffect, useState } from "react";
import { supabase } from "@/lib/supabase";

export const FORUM_CATEGORIES = [
  { value: "general", label: "Général" },
  { value: "idee", label: "Idée" },
  { value: "bug", label: "Bug" },
  { value: "entraide", label: "Entraide" },
  { value: "selfhost", label: "Self-host" },
  { value: "showcase", label: "Vos groupes" },
] as const;

export type ForumCategory = (typeof FORUM_CATEGORIES)[number]["value"];

export function categoryLabel(value: string): string {
  return FORUM_CATEGORIES.find((c) => c.value === value)?.label ?? value;
}

export type ForumMember = {
  id: string;
  name: string;
  group_id: string | null;
};

/**
 * Membre Backline correspondant au compte Supabase Auth connecté.
 * null = visiteur anonyme (lecture seule sur le forum).
 */
export function useForumMember(): { member: ForumMember | null; loading: boolean } {
  const [member, setMember] = useState<ForumMember | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let active = true;

    const load = async () => {
      const {
        data: { session },
      } = await supabase.auth.getSession();
      const userId = session?.user?.id;
      if (!userId) {
        if (active) {
          setMember(null);
          setLoading(false);
        }
        return;
      }
      const { data } = await supabase
        .from("members")
        .select("id, name, group_id")
        .eq("user_id", userId)
        .maybeSingle();
      if (active) {
        setMember(data ?? null);
        setLoading(false);
      }
    };

    load();
    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange(() => load());
    return () => {
      active = false;
      subscription.unsubscribe();
    };
  }, []);

  return { member, loading };
}
