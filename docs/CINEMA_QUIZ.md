# Notre cinéma et Notre quiz du jour

Accès : **Univers → Notre cinéma / Notre quiz du jour**. Un nouveau build mobile est nécessaire. Les deux fonctionnalités réutilisent les comptes Supabase et le thème existants.

## Cinéma

`lib/features/cinema` sépare modèles, stockage et présentation. Collection partagée, recherche TMDB, filtres, choix aléatoire animé, session commune de votes, films vus et avis individuels. Actualisation à l’ouverture, au retour au premier plan et périodiquement ; interrogation des votes toutes les trois secondes.

`wedding-cinema` vérifie la session et l’appartenance au couple avant les appels TMDB. `TMDB_READ_TOKEN` reste dans les secrets Supabase. L’ajout récupère les informations côté serveur ; la clé primaire TMDB empêche les doublons. Les RPC déduisent l’auteur de la session.

Affiches : cache disque de 180 fichiers, validité maximale de 30 jours. Collection locale : 30 jours. Le serveur actualise les informations anciennes et supprime les métadonnées TMDB de plus de 150 jours via `cinema-cache-expiry`, sans effacer notes ou statuts. Le logo officiel et l’attribution sont accessibles dans le cinéma. La collection en cache reste consultable hors connexion ; les modifications exigent le réseau.

## Quiz

`lib/features/daily_quiz` contient les modèles, les brouillons locaux par utilisateur et jour, et les écrans. Source : `backend/supabase/seeds/daily_quizzes_v1.json` : 20 thèmes, 100 questions, quatre choix chacun. Les préférences n’ont pas de bonne réponse ; seul le thème culture générale possède un corrigé.

Depuis la migration `017_quiz_guess.sql`, l’édition 2 remplace ces sondages : 60 jours, 180 questions dont 120 posées deux fois avec les rôles inversés (`backend/supabase/seeds/daily_quizzes_v2.json`). Chaque jour, quatre questions `about` portent tour à tour sur l’un et l’autre (la personne concernée répond, l’autre devine), puis une question `who`, `choice` ou `trivia`. Les formulations `guess` contiennent `{n}`, `{de}` et `{que}`, remplacés par le serveur avec le prénom. Le serveur calcule `points`, `score` et `duel`, uniquement après la double participation. Le script est relançable ; un quiz déjà commencé n’est jamais remplacé. Test : `backend/supabase/tests/quiz_guess.mjs`.

Le serveur détermine le jour en Europe/Paris. Le catalogue initial tourne sur un cycle de 20 jours, avec des participations distinctes chaque jour. Les jours déjà attribués conservent leur quiz. Pour enrichir la collection, ajouter de nouveaux identifiants et positions par migration SQL, sans modifier les questions déjà jouées.

Les utilisateurs n’ont aucun accès direct aux tables de quiz. `daily_quiz_get` masque les réponses du partenaire et le corrigé jusqu’à la double participation. `daily_quiz_save` n’écrit que pour l’utilisateur authentifié, contrôle la version, accepte les répétitions identiques et interdit la modification d’une participation terminée.

Les brouillons permettent de poursuivre un quiz déjà chargé hors connexion ; la validation finale exige le serveur. Les conflits entre appareils demandent de reprendre explicitement la version synchronisée. L’historique inclut les jours manqués depuis l’activation, par pages de 20.

## Déploiement

Migrations `009` à `013` déjà appliquées sur le projet existant : ne pas les rejouer manuellement. `wedding-cinema` déployée et secret TMDB configuré. Les notifications et rappels sont décrits ci-dessous.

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


## Séries et notifications

Films et séries partagent la collection, les filtres, les votes, les avis et les statuts à voir / déjà vus. La recherche propose deux onglets. Pour une série, la durée désigne un épisode ; les nombres de saisons et épisodes sont affichés lorsqu’ils sont fournis par TMDB. Il n’y a pas de suivi épisode par épisode.

Les identifiants historiques des films sont conservés. Une série utilise un identifiant interne négatif, le film un positif ; `source_id` expose l’identifiant TMDB absolu et `media_type` distingue `movie` de `tv`. Cette convention évite les collisions sans réécrire les anciennes références. Ne jamais envoyer l’identifiant négatif à TMDB directement.

Les déclencheurs SQL alimentent la file transactionnelle existante :
- Ajout d’un film ou d’une série : notification au partenaire.
- Nouvelle sélection à deux : invitation au partenaire.
- Accord sur une histoire : révélation aux deux partenaires, sans dévoiler le titre dans la notification.
- Premier quiz terminé : invitation au partenaire encore en attente.
- Second quiz terminé : révélation au partenaire qui attendait ; aucune réponse dans le message.

Dans les paramètres de notifications, les catégories Quiz et Cinéma sont indépendantes. Les deux rappels quotidiens sont désactivés par défaut et configurables séparément pour chaque compte, en heure de Paris. Le rappel Quiz est ignoré lorsque la personne a terminé ; le rappel Cinéma exige au moins une envie non visionnée. Ils ne dépendent pas de l’ouverture de l’application.

Le planificateur existant s’exécute chaque minute. Une contrainte unique garantit au maximum un rappel de chaque type par compte et par jour de Paris, y compris au changement d’heure. Pas de rattrapage des minutes manquées. Un rappel expire après vingt minutes ; l’heure choisie et la participation sont revérifiées à l’envoi. Les anciens contenus ne sont pas notifiés à l’installation.

La réponse des préférences conserve uniquement des booléens dans `preferences`, pour rester compatible avec les anciens builds ; les horaires sont transmis séparément dans `reminder_times`. Il faut un nouveau build pour régler les horaires, rechercher des séries et ouvrir les notifications vers les nouveaux écrans.

Fonctions à déployer après migration : `wedding-push-dispatch`, `wedding-push-device`, `wedding-cinema`. Tests supplémentaires : `node --experimental-strip-types backend/supabase/tests/activity_push.mjs` et tests des réglages Flutter. Aucun test de cette implémentation n’envoie de notification réelle.
