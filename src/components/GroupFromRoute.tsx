// Extrait groupId des params de route (segment [groupId]) et fournit le
// contexte groupe à tout l'arbre. Hors segment [groupId], groupId = null.
"use client";

import { useParams } from "next/navigation";
import type { ReactNode } from "react";
import { GroupProvider } from "@/lib/groupContext";

export default function GroupFromRoute({ children }: { children: ReactNode }) {
  const params = useParams<{ groupId?: string }>();
  const groupId =
    typeof params.groupId === "string" && params.groupId.length > 0
      ? params.groupId
      : null;
  return <GroupProvider groupId={groupId}>{children}</GroupProvider>;
}
