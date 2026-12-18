# Notre cinéma et Notre quiz du jour

Accès : **Univers → Notre cinéma / Notre quiz du jour**. Un nouveau build mobile est nécessaire. Les deux fonctionnalités réutilisent les comptes Supabase et le thème existants.

## Cinéma

`lib/features/cinema` sépare modèles, stockage et présentation. Collection partagée, recherche TMDB, filtres, choix aléatoire animé, session commune de votes, films vus et avis individuels. Actualisation à l’ouverture, au retour au premier plan et périodiquement ; interrogation des votes toutes les trois secondes.

`wedding-cinema` vérifie la session et l’appartenance au couple avant les appels TMDB. `TMDB_READ_TOKEN` reste dans les secrets Supabase. L’ajout récupère les informations côté serveur ; la clé primaire TMDB empêche les doublons. Les RPC déduisent l’auteur de la session.

Affiches : cache disque de 180 fichiers, validité maximale de 30 jours. Collection locale : 30 jours. Le serveur actualise les informations anciennes et supprime les métadonnées TMDB de plus de 150 jours via `cinema-cache-expiry`, sans effacer notes ou statuts. Le logo officiel et l’attribution sont accessibles dans le cinéma. La collection en cache reste consultable hors connexion ; les modifications exigent le réseau.

## Quiz

`lib/features/daily_quiz` contient les modèles, les brouillons locaux par utilisateur et jour, et les écrans. Source : `backend/supabase/seeds/daily_quizzes_v1.json` : 20 thèmes, 100 questions, quatre choix chacun. Les préférences n’ont pas de bonne réponse ; seul le thème culture générale possède un corrigé.

Le serveur détermine le jour en Europe/Paris. Le catalogue initial tourne sur un cycle de 20 jours, avec des participations distinctes chaque jour. Les jours déjà attribués conservent leur quiz. Pour enrichir la collection, ajouter de nouveaux identifiants et positions par migration SQL, sans modifier les questions déjà jouées.

Les utilisateurs n’ont aucun accès direct aux tables de quiz. `daily_quiz_get` masque les réponses du partenaire et le corrigé jusqu’à la double participation. `daily_quiz_save` n’écrit que pour l’utilisateur authentifié, contrôle la version, accepte les répétitions identiques et interdit la modification d’une participation terminée.

Les brouillons permettent de poursuivre un quiz déjà chargé hors connexion ; la validation finale exige le serveur. Les conflits entre appareils demandent de reprendre explicitement la version synchronisée. L’historique inclut les jours manqués depuis l’activation, par pages de 20.

## Déploiement

Migrations `009` à `012` déjà appliquées sur le projet existant : ne pas les rejouer manuellement. `wedding-cinema` déployée et secret TMDB configuré. Aucune notification supplémentaire ajoutée.

Depuis `backend`, pour redéployer la fonction :

```sh
supabase functions deploy wedding-cinema --remote=ojgbloqpbwqvrptsjjfr --use-api --yes
```

## Tests

```sh
flutter analyze --no-pub
flutter test --no-pub
node --experimental-strip-types backend/supabase/tests/cinema_api.mjs
PGLITE_MODULE=/chemin/node_modules/@electric-sql/pglite/dist/index.js node backend/supabase/tests/cinema_quiz.mjs
```

Les tests SQL utilisent une base éphémère : contrôles d’accès, votes, réponses cachées, conflits, soumissions répétées, historique. Les tests Flutter couvrent petit écran, texte agrandi, mouvements réduits et reprise réseau. Avant diffusion, essayer la recherche et une session commune sur deux téléphones ; la validation sur appareils physiques reste nécessaire.
