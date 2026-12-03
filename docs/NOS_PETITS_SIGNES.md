# Nos petits signes

Accès : Notre petit univers → Nos petits signes. Les deux membres peuvent initier un signe. Le destinataire peut ajouter une réponse. Chaque contribution envoyée est scellée ; seuls les traits du brouillon courant peuvent être annulés ou effacés. Les favoris sont personnels.

## Tracé et restitution

- Feuille carrée commune au dessin, à la vignette et à la lecture : aucun étirement selon l'écran.
- Format JSON version 1 : `strokes: [[[x, y, milliseconds], ...], ...]`.
- Coordonnées normalisées à cinq décimales ; horodatages provenant des événements tactiles, origine au premier contact. Les pauses entre traits sont conservées.
- Interpolation du segment sous la tête de lecture à chaque image ; aucun segment entre deux traits. Les points isolés restent visibles.
- Premier geste vert forêt, réponse terre rosée. La réponse commence 650 ms après la fin du premier geste. Réduire les mouvements affiche directement le dessin complet.
- Limites par contribution : 80 traits, 6 000 points, 120 secondes. La lecture ne requiert aucun appel réseau.
- Brouillons par compte et par signe dans les préférences locales. Sauvegarde au lever du doigt, pendant le dessin et au passage en arrière-plan. Un brouillon repris continue depuis sa dernière temporalité, sans compter le temps passé hors de l'atelier.

## Synchronisation et sécurité

Migration `backend/supabase/migrations/007_little_signs.sql` : tables `little_signs`, `little_sign_favorites`, RPC `send_little_sign`, `favorite_little_sign`.

Les lectures sont protégées par RLS ; aucune écriture directe n'est accordée au client. Les RPC vérifient `auth.uid()`, l'appartenance au couple et l'identité du destinataire. Une réponse ne peut pas modifier le premier geste. Un UUID stable et un verrou transactionnel assurent des tentatives idempotentes. Après un envoi incertain, le brouillon est verrouillé et la même contribution est réessayée.

Liste paginée de 12 signes. Actualisation automatique de la liste toutes les 15 secondes lorsqu'elle est visible, du détail toutes les 10 secondes ; actualisation manuelle disponible. Les données sont relues après une réponse. Le mode local sert d'atelier, sans prétendre échanger avec un autre compte.

## Notifications

La migration ajoute les événements `sign` et `sign_reply` à la file existante. Chaque création/réponse produit une seule entrée transactionnelle. Le worker réutilise les préférences, l'expiration, les reprises et la vérification d'appartenance de l'infrastructure actuelle. La catégorie « Nos petits signes » est activable séparément. La notification ne contient pas les coordonnées du dessin. Le lien ouvre le détail protégé par RLS.

Déployer la migration une seule fois, puis `wedding-push-device` et `wedding-push-dispatch`. Ces étapes ont été effectuées sur le projet existant. Aucun test de cette fonctionnalité ne doit notifier le partenaire sans accord : les vérifications SQL de production utilisent une transaction annulée.

Les échanges de signes sont multiplateformes. Les notifications push restent celles de l'infrastructure existante, actuellement activée sur iOS.

## Vérification

- `flutter test test/little_signs_test.dart test/signs_widget_test.dart`
- `PGLITE_MODULE=/chemin/pglite/dist/index.js node backend/supabase/tests/signs.mjs`
- Rendu visuel : `flutter test --dart-define=SIGN_PREVIEW=true test/signs_widget_test.dart` écrit `/tmp/little-sign-preview.png`.
- Test à deux : envoyer un signe avec deux traits séparés d'une pause, ouvrir depuis l'autre compte, répondre, vérifier la restitution dans l'ordre et les favoris indépendants.
