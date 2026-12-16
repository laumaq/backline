import Link from "next/link";

export default function Nav() {
  const link =
    "text-sm text-zinc-600 dark:text-zinc-300 hover:text-zinc-900 dark:hover:text-white";
  return (
    <nav className="border-b bg-white/80 dark:bg-zinc-950/80 backdrop-blur sticky top-0 z-20">
      <div className="max-w-3xl mx-auto px-8 py-3 flex items-center gap-6">
        <Link href="/" className="font-semibold text-zinc-900 dark:text-white">
          Black Sun Act
        </Link>
        <Link href="/" className={link}>
          Morceaux
        </Link>
        <Link href="/setlists" className={link}>
          Setlists
        </Link>
        <Link href="/tasks" className={link}>
          Tâches
        </Link>
        <Link href="/planning" className={link}>
          Planning
        </Link>
        <Link href="/chat" className={link}>
          Chat
        </Link>
        <Link href="/record" className={link}>
          Enregistrer
        </Link>
        <Link
          href="/upload"
          className="ml-auto inline-block rounded bg-blue-600 px-3 py-1.5 text-sm text-white hover:bg-blue-700"
        >
          + Nouvelle version
        </Link>
      </div>
    </nav>
  );
}
