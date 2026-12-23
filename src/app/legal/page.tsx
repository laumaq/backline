import Link from "next/link";
/* eslint-disable react/no-unescaped-entities */
// Mentions légales — /legal
export default function LegalPage() {
  return (
    <main className="max-w-3xl mx-auto px-8 py-10 prose dark:prose-invert">
      <h1>Mentions légales</h1>

      <h2>Éditeur</h2>
      <p>
        Laurent Maquestiaux — entreprise individuelle (micro-entreprise)
        <br />
        SIRET : à renseigner à l'obtention du numéro de TVA intracommunautaire
        <br />
        Contact : <a href="mailto:contact@backline.app">contact@backline.app</a>
      </p>

      <h2>Hébergement</h2>
      <p>
        Backline Cloud : Supabase (hébergement UE) pour la base de données, le
        stockage et l'authentification. Le paiement est traité par Paddle
        (Merchant of Record).
      </p>

      <h2>Propriété intellectuelle</h2>
      <p>
        Le code source est open source (AGPL-3.0). Les contenus déposés par les
        utilisateurs (morceaux, partitions, messages) leur appartiennent ; ils
        concèdent à l'éditeur une licence d'hébergement nécessaire au service.
      </p>

      <h2>Documents</h2>
      <ul>
        <li><Link href="/privacy">Politique de confidentialité (RGPD)</Link></li>
        <li><Link href="/terms">Conditions générales d'utilisation</Link></li>
        <li>
          <a href="https://github.com/laumaq/backline">Code source (GitHub)</a>
        </li>
      </ul>
    </main>
  );
}
