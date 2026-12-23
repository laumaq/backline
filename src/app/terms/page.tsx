import Link from "next/link";
/* eslint-disable react/no-unescaped-entities */
// CGU — /terms
export default function TermsPage() {
  return (
    <main className="max-w-3xl mx-auto px-8 py-10 prose dark:prose-invert">
      <h1>Conditions générales d'utilisation</h1>
      <p className="text-sm text-zinc-500">Dernière mise à jour : décembre 2026</p>

      <h2>1. Objet</h2>
      <p>
        Backline est un service de gestion de groupe de musique (bibliothèque de
        morceaux, setlists, planning, chat, mix). L'éditeur est désigné dans les
        <Link href="/legal">mentions légales</Link>.
      </p>

      <h2>2. Offres et tarifs</h2>
      <p>
        Offre gratuite (1 groupe, 5 membres, 20 morceaux, 1 Go de stockage) et
        offre Pro (8 €/mois ou 80 €/an par groupe) payée via Paddle, résiliable à
        tout moment. Les prix sont TTC, TVA incluse quand applicable.
      </p>

      <h2>3. Contenu autorisé</h2>
      <p>
        Le stockage est réservé aux fichiers utiles à l'application : fichiers
        audio pour les morceaux ; PDF, images et fichiers GuitarPro/PowerTab pour
        les partitions. Tout autre type de fichier est refusé automatiquement, de
        même que les fichiers dépassant les limites de taille ou le quota de
        stockage du plan. Backline n'est pas un service de stockage générique.
      </p>

      <h2>4. Vidange des groupes gratuits inactifs</h2>
      <p>
        Un groupe <strong>gratuit</strong> sans activité depuis 12 mois est supprimé
        (définitivement, données comprises). Des avertissements sont envoyés à
        9, 10 et 11 mois, puis 7 jours et 1 jour avant la suppression. Les groupes
        Pro (payants ou offerts) ne sont jamais supprimés pour inactivité.
      </p>

      <h2>5. Disponibilité</h2>
      <p>
        Service fourni « tel quel », sans garantie de disponibilité permanente.
        En cas d'incident majeur, les utilisateurs sont informés par email.
      </p>

      <h2>6. Résiliation et données</h2>
      <p>
        Résiliation à tout moment (compte gratuit : suppression du compte ;
        compte Pro : fin de l'abonnement chez Paddle). Les données sont
        supprimées avec le compte, sauf obligation légale de conservation
        (factures : 10 ans).
      </p>

      <h2>7. Licence du code</h2>
      <p>
        Le code source de Backline est distribué sous licence AGPL-3.0 (voir le
        dépôt GitHub). L'utilisation du service hébergé n'accorde aucun droit
        sur le code.
      </p>

      <h2>8. Droit applicable</h2>
      <p>Droit français. Litiges : tribunaux compétents du ressort du domicile de l'éditeur.</p>
    </main>
  );
}
