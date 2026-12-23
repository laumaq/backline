# Gouvernance de Backline

Backline est un projet open source sous licence [AGPL-3.0](LICENSE). Ce
document décrit qui décide quoi, et comment la communauté participe.

## Modèle : mainteneur à vie bienveillant (BDFL)

Le projet a été créé et est maintenu par Laurent. Il garde la main sur le
projet :

- **Dernière décision** sur les fonctionnalités, la roadmap, les releases et
  l'acceptation des pull requests.
- **Administration** du repo (branches protégées, releases, gestion des
  contributeurs) et de l'infrastructure cloud.
- **Modération** du forum communautaire (voir plus bas).

Ce modèle est assumé et stable : il garantit une vision cohérente du produit
et un interlocuteur clair pour les utilisateurs comme pour les contributeurs.

## Rôles

| Rôle | Comment l'obtenir | Pouvoirs |
|---|---|---|
| Contributeur | Une PR fusionnée | Proposer du code, des issues, voter sur le forum |
| Modérateur forum | Nommé par le mainteneur | Masquer/supprimer des messages, gérer les signalements |
| Mainteneur | Fondateur du projet | Tout ce qui précède + décisions finales |

Les modérateurs sont désignés parmi les contributeurs actifs et de confiance ;
la liste est tenue à jour par le mainteneur.

## Où se passent les décisions

- **GitHub (issues, PR, Discussions)** : source de vérité technique. Les bugs,
  les propositions de code et les décisions d'architecture y sont documentés.
- **Forum dans l'app** (`/forum`) : discussion communautaire. Les catégories
  « Idée » et « Bug » alimentent la réflexion produit ; les **votes** sur les
  sujets sont un signal fort pris en compte pour la roadmap, sans être
  contraignants : la décision finale reste au mainteneur, qui explique ses
  arbitrages dans les issues ou les notes de release.
- **Roadmap** : publiée et mise à jour par le mainteneur ; les sujets de forum
  les plus votés y sont régulièrement examinés.

## Contribuer

Le processus de contribution (fork, branches, tests, DCO) est décrit dans
[CONTRIBUTING.md](CONTRIBUTING.md). En soumettant une contribution, tu
acceptes qu'elle soit publiée sous AGPL-3.0.

## Conduite et modération

Le [Code de conduite](CODE_OF_CONDUCT.md) s'applique partout : repo, forum,
discussions. Sur le forum :

- la lecture est publique, la participation exige un compte (anti-spam) ;
- tout utilisateur peut signaler un message au mainteneur ;
- les modérateurs peuvent masquer ou supprimer tout message contraire au code
  de conduite, avec explicitation de la raison ;
- en cas de désaccord de modération, le mainteneur arbitre en dernier ressort.

## Évolution de ce document

Ce document est versionné dans le repo. Toute modification passe par une PR
reviewée par le mainteneur. Un changement de modèle de gouvernance (par
exemple vers un comité) ne se fera qu'avec l'accord du mainteneur et une
transition documentée.
