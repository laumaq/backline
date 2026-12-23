import Link from "next/link";
/* eslint-disable react/no-unescaped-entities */
// Politique de confidentialité (RGPD) — /privacy
export default function PrivacyPage() {
  return (
    <main className="max-w-3xl mx-auto px-8 py-10 prose dark:prose-invert">
      <h1>Politique de confidentialité</h1>
      <p className="text-sm text-zinc-500">Dernière mise à jour : décembre 2026</p>

      <h2>Responsable du traitement</h2>
      <p>
        Backline est édité par Laurent Maquestiaux (entreprise individuelle),
        contact : <a href="mailto:contact@backline.app">contact@backline.app</a>.
        Aucun DPO n'est désigné (traitement à petite échelle) ; toute question
        RGPD passe par ce contact.
      </p>

      <h2>Données collectées</h2>
      <ul>
        <li><strong>Compte</strong> : email, mot de passe (haché), nom du groupe et des membres.</li>
        <li><strong>Contenu du groupe</strong> : morceaux audio, partitions, commentaires, chat, planning, tâches, préférences de notification.</li>
        <li><strong>Techniques</strong> : logs serveur (adresse IP, horodatage) conservés 30 jours.</li>
      </ul>

      <h2>Finalités et bases légales</h2>
      <ul>
        <li>Fourniture du service (exécution du contrat, art. 6.1.b RGPD).</li>
        <li>Paiement des abonnements via Paddle, notre sous-traitant (art. 6.1.b et 6.1.c).</li>
        <li>Obligations légales et fiscales (art. 6.1.c).</li>
      </ul>

      <h2>Sous-traitants et transferts</h2>
      <ul>
        <li>Hébergement et base de données : Supabase (UE, standard contractuel UE pour les CDN).</li>
        <li>Paiement : Paddle (Merchant of Record, UE/US, clauses contractuelles types).</li>
        <li>En self-host, aucune donnée ne quitte votre serveur.</li>
      </ul>

      <h2>Durée de conservation</h2>
      <p>
        Données du compte : tant que le compte est actif. Groupes gratuits
        inactifs depuis 12 mois : avertissements à 9, 10, 11 mois puis suppression
        (voir <Link href="/terms">CGU</Link>). Logs : 30 jours.
      </p>

      <h2>Vos droits</h2>
      <p>
        Accès, rectification, effacement, portabilité, limitation et opposition :
        écrivez à <a href="mailto:contact@backline.app">contact@backline.app</a>.
        La suppression de votre compte est possible à tout moment depuis
        <strong> Réglages → Supprimer mon compte</strong> (aussi exigé par les stores),
        ou via l'API <code>/api/account/delete</code>. Réponse sous 30 jours ;
        réclamation possible auprès de la CNIL (cnil.fr).
      </p>

      <h2>Cookies</h2>
      <p>
        Backline n'utilise aucun cookie publicitaire ni de tracking. Seuls des
        stockages locaux techniques (identité du portail invité, préférences
        d'affichage) sont utilisés.
      </p>
    </main>
  );
}
