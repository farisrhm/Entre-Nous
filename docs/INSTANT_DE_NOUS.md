# L’instant de nous

Un signal par jour à une heure surprise (10 h – 21 h, Paris), jusqu’au 23 janvier 2027 inclus. Chacun envoie une photo ; celle de l’autre reste scellée tant qu’on n’a pas envoyé la sienne.

- `015_daily_moments.sql` tire les heures une seule fois, à partir du lendemain de l’installation. Aucun accès client direct aux tables : `list_moments` et `send_moment` uniquement. Une règle Storage scelle aussi le fichier.
- Un instant reste ouvert jusqu’au signal suivant. Une photo envoyée est définitive.
- Notifications `moment` (signal, aux deux) et `moment_ready` (révélation, au premier qui a envoyé), via la file existante. Catégorie `moment` dans les réglages.
- Film : chaque journée révélée forme une scène, 31 journées maximum.

## Déploiement, dans cet ordre

1. Installer sur les deux iPhones la version contenant cet écran.
2. Appliquer `015_daily_moments.sql` une seule fois dans SQL Editor.
3. Depuis `backend` : `supabase functions deploy wedding-push-device wedding-push-dispatch --remote=ojgbloqpbwqvrptsjjfr --use-api --yes`

`wedding-push-device` lit la colonne créée par la migration : ne pas le déployer avant.

Test : `PGLITE_MODULE=… node backend/supabase/tests/daily_moments.mjs`
