// Logo Backline (SVG inline) + variante plein écran pour le splash de chargement.
"use client";

import Image from "next/image";

export default function Logo({
  size = 32,
  className = "",
}: {
  size?: number;
  className?: string;
}) {
  return (
    <Image
      src="/logo.svg"
      alt="Backline"
      width={size}
      height={size}
      className={className}
      priority
    />
  );
}

/** Splash plein écran affiché pendant la vérification de session/groupe. */
export function Splash() {
  return (
    <main className="min-h-screen flex flex-col items-center justify-center bg-white dark:bg-zinc-950">
      <div className="animate-pulse">
        <Logo size={72} />
      </div>
      <p className="mt-4 text-sm text-zinc-500">Backline…</p>
    </main>
  );
}
