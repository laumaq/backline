# Publication mobile — Google Play & App Store

## Builds

```bash
cd mobile
flutter build apk --debug                 # test local rapide (buildé : build/app/outputs/flutter-apk/app-debug.apk)
flutter build appbundle --release         # AAB pour Google Play
flutter build ipa --release                 # IPA pour App Store (nécessite macOS + Xcode)
```

Pré-requis release : keystore Android (`android/app/upload-keystore.jks` +
`android/key.properties`), icônes, version dans `pubspec.yaml`.

## Fiche Google Play (texte prêt à copier)

- **Titre** : Backline — groupe de musique
- **Description courte** : Morceaux, setlists, planning, chat et mix pour ton groupe.
- **Description longue** :
  > Backline centralise tout ce qui fait tourner un groupe de musique :
  > bibliothèque de morceaux avec lecture et commentaires horodatés,
  > setlists avec tonalité/capo, planning des répétitions et concerts avec
  > présences, sondages de disponibilité, chat (général + par morceau),
  > tâches assignées, métronome, accordeur, enregistrement, partitions PDF
  > et mix multipiste. Compte gratuit ; offre Pro pour plus de stockage.
  > Open source (AGPL-3.0).
- **Catégorie** : Musique et audio
- **Âge** : tout public
- **Confidentialité** : données du compte et du groupe stockées sur Supabase
  (UE), jamais revendues, pas de publicité.

## Fiche App Store (texte prêt à copier)

- **Nom** : Backline
- **Sous-titre** : Gestion de groupe de musique
- **Description** : idem Play, + « Synchronisé avec le portail web Backline. »
- **Mots-clés** : groupe, musique, setlist, répétition, concert, mix, métronome
- **Catégorie** : Musique

## Checklist avant soumission

- [ ] Compte développeur Play (25 $ unique) / Apple (99 $/an)
- [ ] Keystore signé + `key.properties` (jamais commité)
- [ ] Icônes 1024 px (App Store) et adaptive icon (Play)
- [ ] Captures 6,5" et 5,5" (App Store), téléphone + tablette 7"/10" (Play)
- [ ] URL de politique de confidentialité publique (à héberger avec le domaine)
- [ ] Suppression de compte disponible dans l'app (exigé par les deux stores)
- [ ] TestFlight / track interne Play avant mise en prod
 
## Liens utiles

- Play Console : https://play.google.com/console
- App Store Connect : https://appstoreconnect.apple.com
