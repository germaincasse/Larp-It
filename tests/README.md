# Tests

Suite autonome (pas d'addon) : un runner `SceneTree` qui charge `tests/cases/*.gd`.

## Lancer

```
tests/run.sh                  # tests rapides (environ 40 s)
tests/run.sh --integration    # plus la partie complete avec bots (environ 2 min de plus)
tests/run.sh --only=scoring   # seulement les fichiers dont le nom contient "scoring"
```

`run.sh` prend le verrou `%TEMP%/godot_test.lock` (un seul Godot de test a la fois), lance le
Godot 4.8 console en `--headless --audio-driver Dummy`, et le relache a la fin. Autre binaire :
variable `GODOT`. Sortie : lignes `[TESTS] ECHEC fichier::test : cause`, puis
`[TESTS] TESTS: N ok, M echecs (duree)`. Code de sortie 1 s'il y a un echec.

Un segfault a la fermeture de Godot (connu, preexistant) vient apres le resume : le resume
fait foi, pas le code de sortie du processus si le resume est absent.

## Fichiers

| Fichier | Couvre |
|---|---|
| `test_translations` | `ui.csv` / `hacks.csv` : 10 colonnes, cellules pleines, formats, cles en conflit, `.translation` a jour |
| `test_tutorial` | `tutorial_window.gd` : 9 pages dans les 10 langues, formatage `%` |
| `test_voice_dsp` | `VoiceDsp` : 1 kHz, 14 kHz, limiteur, nombre d'echantillons |
| `test_voice_playback` | `Voice` : matelas et retard borne a la lecture, micro illisible par Godot |
| `test_scoring` | `Game._finish_vote`, `ranking`, `score_of`, ligne du taux de demasquage (`catch_row`) |
| `test_vote_slots` | places du vote (`vote_ui._assign`) : classement et accusation independants |
| `test_args`, `test_profile` | `Args`, `Profile` (codes de touches, valeurs par defaut, XP, volume par joueur), `TextSize` |
| `test_graphics` | `Graphics` : effets coupes en Low et Medium, rendus a l'identique en High ; Auto descend cran par cran |
| `test_game_data` | reglages, themes, hacks, objets, chapeaux, succes, etoiles, evenements |
| `test_text_filter` | `Profanity`, `TextFilter` |
| `test_load_all` | chaque `.gd` et `.tscn` (hors `addons/`, `roblox/`) se charge, et survit a un reenregistrement par l'editeur 4.8 |
| `test_existing_checks` | rejoue `tools/check_*` |
| `test_rejoin` | retour d'un joueur deconnecte : role, tour de parole, votes, points |
| `test_breakout` | hack casse-briques : 6 a 12 briques, places au hasard, les memes avec la meme graine |
| `test_larper_phone` | telephone du larpeur : echange de sujets, PC du telephone tourne (batterie, Close, touche R), bluff des notes tournees pour tous |
| `test_lobby_code` | code de salon : forme, saisie toleree, recherche du code exact |
| `test_router` | perte du Wi-Fi : risque selon les hacks recus, un code par joueur, melange et affichage des routeurs (code et nom), larpeur jamais coupe ; cle USB du larpeur : copiee assis, lancee devant le routeur de la cible, une fois par copie, qui fait des etincelles (gresillement entendu dans la salle des serveurs seulement) ; pastille de la cle (larpeur debout en recherche) |
| `test_teams` | mode equipes : paires (trio si impair), salles vocales privees, ecran partage relu, adresses partagees sans reseau local |
| `test_slides` | application Pointless : diaporama relu (expose, coequipiers), zones dans la diapositive, texte jamais lu comme du BBCode, resultats Bing Images, disposition a quatre fenetres |
| `test_match_moves` | hote parti en pleine partie : points et historique sous les nouveaux ids, reglages empruntes puis rendus, rien de secret envoye aux invites |
| `slow_host_leaves` | hote tue en pleine 2e manche : un invite prend la suite, les autres le retrouvent, points gardes, jusqu'a FINAL (seulement avec `--integration`) |
| `slow_local_game` | parties locales hote + 2 bots jusqu'a FINAL, modes classique, complice et equipes (seulement avec `--integration`) |
| `slow_rejoin_game` | le larpeur coupe puis relance en pleine manche (seulement avec `--integration`) |

## Ajouter un test

Creer `tests/cases/test_xxx.gd` avec `extends "res://tests/test_case.gd"` et des methodes
`test_*` qui appellent `ok`, `eq`, `near`, `fail`. Un test sans aucune assertion est
signale en echec (signe d'une erreur de script).
