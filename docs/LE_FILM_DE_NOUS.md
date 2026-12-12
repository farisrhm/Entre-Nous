# Le film de nous

Depuis **Souvenirs → un souvenir → Le film de nous**, créer un film de 2 à 8 photos, dans leur ordre actuel. Durée automatique de 16 à 28 secondes, portrait 720 × 1280, H.264 à 24 images/seconde. Musique originale facultative, export MP4 avec audio AAC. Les images sont téléchargées via le dépôt privé existant puis traitées sur le téléphone. Aucun service de génération ni nouvelle table Supabase.

L’aperçu lit le véritable MP4. L’enregistrement utilise Photos (autorisation d’ajout uniquement) sur iOS, MediaStore sur Android 10+, et un sélecteur de destination sur Android plus ancien. Le partage utilise la feuille système existante. Les fichiers temporaires sont supprimés à la fermeture de l’écran ; les vidéos enregistrées restent dans la photothèque. Garder l’écran ouvert pendant la création ; la mise en arrière-plan interrompt le travail. Annulation et échec conservent les souvenirs intacts.

## Architecture

- `film_scene.dart` : composition déterministe, temporalité, zoom lent et fondus ; même rendu pour toutes les plateformes. L’option de réduction des mouvements désactive le zoom.
- `film_exporter.dart` : résolution des images, décodage borné, rendu une image à la fois, transfert RGBA, progression et nettoyage. Aucun lot de centaines d’images en mémoire.
- `memory_film_page.dart` : création, erreurs et nouvel essai, aperçu, enregistrement et partage.
- `ios/Runner/MemoryFilmPlugin.swift` : AVAssetWriter et mixage AVFoundation sur une file dédiée.
- `android/.../MemoryFilmPlugin.kt` : MediaCodec, entrée YUV flexible, audio AAC et MediaMuxer sur un worker dédié.
- `scripts/create_film_music.py` : source reproductible de la mélodie originale, sans échantillon ou enregistrement externe. Les fondus audio sont appliqués à la durée exacte du film avant encodage.

## Vérification

```sh
flutter test test/memory_film_test.dart test/thought_action_test.dart
flutter test integration_test/memory_film_test.dart -d <simulateur-ou-emulateur>
node --experimental-strip-types backend/supabase/tests/thoughts.mjs
flutter analyze
```

Le test natif crée un film musical et un film silencieux, vérifie dimensions/durée/lecture et enregistrement dans la photothèque, puis l’annulation et le redémarrage de l’encodeur. Il utilise uniquement des photos embarquées, sans connexion ni notification. Les fichiers de test sont créés dans le cache et la photothèque du simulateur uniquement. Sur iOS, autoriser `photos-add` avec `xcrun simctl privacy <id> grant photos-add fr.jusquanous.jusquaNous` avant de démarrer le test (modifier cette autorisation pendant le test peut arrêter l’app).

## Nouvelle attention

`annoyed` correspond à **Tu m’énerves**. La notification affiche ce titre et `Faris : tu m’énerves` ou `Alyssa : tu m’énerves`. Même confidentialité et même limitation de fréquence que les autres attentions.

Après connexion à Supabase, déployer depuis `backend` :

```sh
supabase functions deploy wedding-save wedding-push-dispatch --remote=ojgbloqpbwqvrptsjjfr --use-api --yes
```

Un nouveau build de l’app est nécessaire pour le sélecteur et le film. Aucun changement de données ou de schéma n’est nécessaire.
