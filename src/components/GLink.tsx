// Lien scopé au groupe courant : GLink href="/tracks" -> "/<groupId>/tracks".
// À utiliser dans toutes les pages sous /[groupId]. Hors contexte groupe
// (pages publiques), le href est inchangé.
"use client";

import Link from "next/link";
import type { ComponentProps } from "react";
import { useGroup } from "@/lib/groupContext";

export default function GLink({
  href,
  ...rest
}: ComponentProps<typeof Link>) {
  const { gpath } = useGroup();
  return <Link href={gpath(String(href))} {...rest} />;
}
