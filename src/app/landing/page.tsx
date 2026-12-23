// Landing publique /landing — présentation de Backline, tarifs et CTA.
// Sert de page d'accueil marketing en attendant un domaine dédié ;
// le portail du groupe reste à /.
import Link from "next/link";

const FEATURES = [
  { title: "Bibliothèque de morceaux", text: "Uploads audio, waveform, commentaires horodatés, partitions PDF." },
  { title: "Setlists & planning", text: "Setlists avec tonalité/capo, répétitions récurrentes, concerts, présences." },
  { title: "Chat du groupe", text: "Canal général + canal par morceau, réponses, badges de non-lus." },
  { title: "Mix multipiste", text: "Projets de mix : pistes, clips, automation volume/pan, EQ 3 bandes." },
  { title: "Tâches & sondages", text: "To-do assignés, doodles de disponibilité, notifications in-app." },
  { title: "Open source (AGPL-3.0)", text: "Auto-hébergeable gratuitement en Docker, ou hébergé clé en main." },
];

export default function LandingPage() {
  return (
    <main className="min-h-screen bg-white dark:bg-zinc-950 text-zinc-900 dark:text-zinc-100">
      <header className="max-w-5xl mx-auto px-8 py-6 flex items-center justify-between">
        <span className="text-xl font-bold">Backline</span>
        <nav className="flex gap-4 text-sm">
          <Link href="/pricing" className="hover:underline">Tarifs</Link>
          <Link href="/login" className="hover:underline">Se connecter</Link>
          <Link href="/signup" className="rounded bg-blue-600 px-3 py-1.5 text-white hover:bg-blue-700">
            Créer mon compte
          </Link>
        </nav>
      </header>

      <section className="max-w-3xl mx-auto px-8 py-16 text-center">
        <h1 className="text-4xl font-bold mb-4">
          Toute la logistique de ton groupe, au même endroit.
        </h1>
        <p className="text-lg text-zinc-600 dark:text-zinc-400 mb-8">
          Morceaux, setlists, répétitions, concerts, chat et mix — Backline remplace
          le groupe WhatsApp + le drive + le doodle + le tableur.
        </p>
        <div className="flex justify-center gap-3">
          <Link
            href="/signup"
            className="rounded bg-blue-600 px-5 py-2.5 text-white hover:bg-blue-700"
          >
            Commencer gratuitement
          </Link>
          <Link
            href="/pricing"
            className="rounded border px-5 py-2.5 hover:bg-zinc-100 dark:hover:bg-zinc-900"
          >
            Voir les tarifs
          </Link>
        </div>
      </section>

      <section className="max-w-5xl mx-auto px-8 py-10 grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
        {FEATURES.map((f) => (
          <div key={f.title} className="rounded-xl border p-5">
            <h2 className="font-semibold mb-1">{f.title}</h2>
            <p className="text-sm text-zinc-600 dark:text-zinc-400">{f.text}</p>
          </div>
        ))}
      </section>

      <section className="max-w-3xl mx-auto px-8 py-10 text-center">
        <h2 className="text-2xl font-semibold mb-3">Gratuit, ou Pro à 8 €/mois</h2>
        <p className="text-zinc-600 dark:text-zinc-400 mb-4">
          L&apos;offre gratuite suffit pour un groupe. Le Pro débloque les membres illimités
          et 20 Go de stockage. Paiement via Paddle, résiliable à tout moment.
        </p>
        <p className="text-sm text-zinc-500">
          Envie de maîtriser tes données ? Backline est open source (AGPL-3.0) et
          s&apos;auto-héberge en Docker — voir le{" "}
          <a
            href="https://github.com/laumaq/backline"
            className="underline"
            target="_blank"
            rel="noreferrer"
          >
            dépôt GitHub
          </a>
          .
        </p>
      </section>

      <footer className="max-w-5xl mx-auto px-8 py-8 border-t text-sm text-zinc-500 flex flex-wrap gap-4">
        <a href="/legal" className="hover:underline">Mentions légales</a>
        <a href="/privacy" className="hover:underline">Confidentialité (RGPD)</a>
        <a href="/terms" className="hover:underline">CGU</a>
        <a href="/pricing" className="hover:underline">Tarifs</a>
      </footer>
    </main>
  );
}
