# Recevoir les messages de Driftline sur ton serveur Discord

## C'est quoi, un webhook ?

Un **webhook**, c'est une **adresse secrète** qui permet à Driftline de poster des messages dans **un salon** de ton serveur Discord, comme une boîte aux lettres.

- Un webhook est lié à **un seul salon**.
- Quiconque connaît l'adresse peut écrire dans ce salon. **Ne la donne à personne**, ne la colle ni dans un message ni dans une capture d'écran.
- Driftline la garde cachée : elle n'apparaît jamais dans ses journaux.

## Ce qu'on va faire

On crée **un salon par type de message**, puis un webhook dans chacun :

| Salon | Ce que Driftline y envoie | Cases à cocher dans Driftline |
|---|---|---|
| `#marchands` | Mari, Jester, Rin… qui arrivent, et ce qui a été acheté ou vendu | **Merchants** |
| `#captures` | Une photo de l'inventaire et des auras, de temps en temps | **Screenshots** |
| `#auras` | Les nouvelles auras de l'onglet Server du chat, toutes les quelques minutes | **Auras** |
| `#erreurs` | Quand la macro s'arrête ou a un problème | **Errors** |

Tu peux aussi tout mettre dans un seul salon : un seul webhook avec toutes les cases cochées.

## Étape 1 : créer les salons

Sur ton serveur **solsrng/driftline** :

1. Clique sur le **+** à côté de « Salons textuels ».
2. Choisis **Textuel**, tape le nom (`marchands`), puis **Créer le salon**.
3. Recommence pour `captures` et `erreurs`.

## Étape 2 : créer un webhook dans un salon

Pour le salon `#marchands` :

1. Passe la souris sur le salon et clique sur la **roue dentée** (« Modifier le salon »).
2. Va dans **Intégrations**.
3. Clique sur **Webhooks**, puis **Nouveau webhook**.
4. Discord crée un webhook appelé « Captain Hook » ou « Spidey Bot ». Tu peux le renommer **Driftline**.
5. Clique sur **Copier l'URL du webhook**. L'adresse est maintenant copiée, comme avec Cmd + C.
6. Clique sur **Enregistrer les modifications** en bas.

## Étape 3 : le coller dans Driftline

1. Ouvre Driftline, onglet **Settings**, partie **Discord webhooks**.
2. Dans **Name**, écris le nom du salon (`marchands`).
3. Clique dans **Paste webhook URL** et colle avec **Cmd + V**.
4. Clique sur **Add**.
5. Sous le webhook ajouté, laisse cochée seulement la bonne case : pour `marchands`, uniquement **Merchants**. Décoche **Biomes** (les messages de biomes arriveront dans une prochaine version du guide).
6. Clique sur **Send test**. Un message « test » doit apparaître dans le salon sur Discord. Si oui, c'est bon ✅.

Recommence les étapes 2 et 3 pour `captures`, `auras` et `erreurs`, en cochant à chaque fois la case du tableau.

Pour les auras : onglet **Extras**, partie **New auras on Discord**, choisis tous les combien. Désactive toi-même les messages **Global** dans le chat Roblox, pour ne voir que les auras de ton serveur.

## Si ça ne marche pas

- **« Send test » affiche une erreur en rouge :** l'adresse est sûrement incomplète. Supprime le webhook (la poubelle) et recolle l'URL depuis Discord.
- **L'adresse a fuité** (tu l'as montrée à quelqu'un) : dans Discord, salon → Intégrations → Webhooks, **supprime** ce webhook et crée-en un nouveau. L'ancienne adresse ne marchera plus.
