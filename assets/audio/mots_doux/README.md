# La boîte à mots doux — enregistrements de Faris

Huit vrais enregistrements ont été intégrés depuis le dossier « Boite a son » : Te extraño, Tu me manques, Te quiero, Mi amor, Ma princesse, Ma future femme, Je pense à toi et Un beso. Les MP3 sources ont été convertis en AAC/M4A mono à 44,1 kHz sans couper les voix ; les originaux restent intacts. Aucun faux fichier audio n’a été créé.

Pour compléter les autres phrases, ajouter ici les vrais enregistrements `.m4a` (AAC dans un conteneur M4A, par exemple exportés depuis Dictaphone).

| Phrase | Fichier attendu |
| --- | --- |
| Te extraño | `te_extrano.m4a` |
| Tu me manques | `tu_me_manques.m4a` |
| Te quiero | `te_quiero.m4a` |
| Je t’aime | `je_t_aime.m4a` |
| Mi amor | `mi_amor.m4a` |
| Mi vida | `mi_vida.m4a` |
| Ma princesse | `ma_princesse.m4a` |
| Mon amour | `mon_amour.m4a` |
| Ma future femme | `ma_future_femme.m4a` |
| Je pense à toi | `je_pense_a_toi.m4a` |
| Un beso | `un_beso.m4a` |
| Tu es magnifique | `tu_es_magnifique.m4a` |
| Je t’embrasse | `je_t_embrasse.m4a` |
| Te amo | `te_amo.m4a` |

Le catalogue central se trouve dans `lib/features/surprises/domain/sweet_words.dart`.
Seuls les chemins réellement présents dans le manifeste des assets entrent dans le tirage. Tu peux commencer avec un seul enregistrement ; aucune phrase sans fichier n’est révélée.

Après ajout des fichiers, reconstruire l’application pour les inclure dans son bundle. Il ne suffit pas de renommer un autre format en `.m4a` : exporter réellement en M4A/AAC.

La lecture utilise le lecteur natif déjà intégré via `video_player`, sans interface vidéo, réseau ni voix synthétique. Le son s’arrête lorsque la boîte se ferme ou que l’application passe à l’arrière-plan. Le calendrier conserve son déverrouillage existant : troisième case, le 27 décembre 2026 à minuit à Paris, puis accessible les jours suivants.
