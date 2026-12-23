// Contexte groupe courant (segment [groupId]) + helper de liens scopés.
"use client";

import { createContext, useCallback, useContext, type ReactNode } from "react";
import { setActiveGroup, gpath as gp } from "@/lib/groupStamp";

type GroupCtx = {
  groupId: string | null;
  /** Construit un chemin scopé : gpath("/tracks") -> "/<groupId>/tracks". */
  gpath: (p: string) => string;
};

const Ctx = createContext<GroupCtx>({ groupId: null, gpath: (p) => p });

export function GroupProvider({
  groupId,
  children,
}: {
  groupId: string | null;
  children: ReactNode;
}) {
  setActiveGroup(groupId);
  const gpath = useCallback((p: string) => gp(groupId, p), [groupId]);
  return <Ctx.Provider value={{ groupId, gpath }}>{children}</Ctx.Provider>;
}

export const useGroup = () => useContext(Ctx);
