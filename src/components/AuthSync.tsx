// AuthSync — maintient le groupe courant et l'identité membre alignés sur
// la session Supabase Auth, au chargement et à chaque changement de session.
// Rend null : composant invisible monté dans le layout racine.
"use client";

import { useEffect } from "react";
import { supabase } from "@/lib/supabase";
import { signOutAndReset, syncSessionToGroup } from "@/lib/auth";

export default function AuthSync() {
  useEffect(() => {
    syncSessionToGroup();
    const { data: sub } = supabase.auth.onAuthStateChange((event) => {
      // setTimeout : ne jamais appeler supabase.auth.* directement dans le
      // callback onAuthStateChange (risque de deadlock sur le verrou interne).
      if (event === "SIGNED_IN" || event === "TOKEN_REFRESHED") {
        setTimeout(() => syncSessionToGroup(), 0);
      } else if (event === "SIGNED_OUT") {
        setTimeout(() => signOutAndReset(), 0);
      }
    });
    return () => sub.subscription.unsubscribe();
  }, []);

  return null;
}
