class_name GameRules
extends Resource
## Reglages d'une partie : durees et bareme. Editable dans l'inspecteur
## (res://data/game_rules.tres). Les durees sont en secondes.

@export_group("Partie")
## Nombre de manches d'une partie. 2 (au lieu de 3, playtest du 2026-12-18) : 3 manches
## faisaient trop long, surtout a beaucoup de joueurs.
@export_range(1, 10) var rounds: int = 2
## Nombre minimum de joueurs pour lancer.
@export_range(2, 8) var min_players: int = 3
## Avant chaque manche, chacun ecrit un sujet, donne au hasard a un autre joueur.
## Mode normal ; decoche = "Expert Mode" (sujets tires dans la liste des themes).
@export var player_topics: bool = true
## Masque les gros mots dans ce qu'ecrivent les joueurs (noms, sujets, notes, chat), voir Profanity.
@export var profanity_filter: bool = true
## Pendant les exposes, le telephone montre les notes du joueur. Decoche par l'hote : les
## orateurs parlent sans notes (le telephone garde l'heure et les defis de la roue).
@export var phone_notes: bool = true
## Pouvoir Swap du telephone du larpeur (echanger les sujets de deux joueurs). Retire pour l'instant
## (playtest du 2026-12-18 : trop chaud) : l'appli est cachee (PhoneApps.shown_apps), l'hote refuse.
@export var subject_swap: bool = false
## Application Pointless : diapositives faites pendant la recherche, montrees sur l'ecran geant
## pendant l'expose. Case "Slides" du lobby ; decoche : ni Pointless ni recherche d'images.
@export var slides: bool = false
## Mode "Larper + Accomplice", choisi dans le lobby, tout sur la scene TEDx, sans PC ni
## exposes : chacun ecrit une question ("Pokemon prefere ?"), une est
## tiree (jamais celle du larpeur, qui ne la voit pas). Tous sauf le larpeur y tapent des reponses
## (answers_time, answer_points chacune) ; chacun recoit une des siennes comme sujet. Le larpeur
## recoit la reponse d'un autre joueur, qui devient son complice. Puis debat en
## cercle (debate_time, accelere par les buzzers), vote, le plus designe est elimine, et on
## recommence jusqu'a demasquer le larpeur ou qu'il ne reste que deux joueurs.
@export var accomplice_mode: bool = false
## Mode "Teams", choisi dans le lobby (jamais avec accomplice_mode) : une manche classique, mais
## par equipes de 2 (3 si le compte est impair) qui ont le meme sujet. Pendant l'annonce et la
## recherche, chaque equipe partage un seul ordinateur (souris de chacun avec son nom) et une
## salle vocale privee. Le larpeur est dans une equipe lui aussi, sans que son coequipier le sache.
@export var team_mode: bool = false

@export_group("Durees (secondes)")
## Temps pour ecrire son sujet (mode player_topics). 55 (au lieu de 40, playtest du 2026-12-18).
@export var write_time: float = 55.0
## Annonce du theme et des roles.
@export var intro_time: float = 7.5
## Phase de recherche sur les PC. 300 (au lieu de 180, playtest du 2026-12-18) ; finie plus
## tot quand tout le monde a clique Ready (Game.research_ready).
@export var research_time: float = 300.0
## Temps laisse au larpeur sur son PC pendant la recherche, avec tout internet. 0 (par defaut,
## retour du test du 2026-12-06) : il ne recupere jamais son PC et improvise sur scene.
@export var larper_window: float = 0.0
## Annonce de l'orateur suivant (et roue des evenements, TalkEvents).
@export var talk_intro_time: float = 7.0
## Duree d'un expose. 90 (retour a 90 apres un essai a 60, playtest du 2026-12-18 : trop court
## pour expliquer et dessiner).
@export var talk_time: float = 90.0
## Temps pour voter.
@export var vote_time: float = 120.0
## (accomplice_mode) Temps pour taper ses reponses a la question (fini plus tot quand tout le
## monde a valide).
@export var answers_time: float = 45.0
## (accomplice_mode) Debat en cercle avant chaque vote. Chaque buzz fait tourner le chrono
## plus vite, jusqu'a debate_max_speed quand tout le monde a buzze.
@export var debate_time: float = 180.0
@export var debate_max_speed: float = 4.0
## Defis de la roue (TalkEvents.PROMPTS) : temps du public pour juger si l'orateur l'a tenu
## (fini plus tot quand tout le monde a vote), et points donnes une fois selon la majorite
## (+ si plus de oui, - si plus de non, rien en cas d egalite).
@export var judge_time: float = 12.0
@export var challenge_vote_points: int = 100
## Affichage des resultats avant de passer automatiquement a la suite.
@export var results_time: float = 46.0

@export_group("Bareme")
## Points donnes a un expose classe 1er, 2e, 3e par un votant (moins de places a moins de
## 5 joueurs ; un expose non classe ne recoit rien). La derniere valeur n'est pas
## un bouton du vote : c'est celle du joueur que le votant designe comme larpeur.
@export var rank_points: Array[int] = [300, 200, 150, 25]
## Buzzers : l'orateur gagne ces points par seconde d'expose jusqu'a ce que tout le public ait
## buzze (en plus du vote), quel que soit le nombre de spectateurs. Un buzz seul ne lui retire
## rien : sinon chacun aurait interet a buzzer des la premiere seconde pour lui retirer des points.
## 3.3 : un expose de 90 s tenu jusqu'au bout rapporte environ 300, autant qu'une 1re place au vote.
@export var buzz_points_per_second: float = 3.3
## Quand tout le public a buzze : mort de l'orateur (SpeakerDeath) pendant ces secondes, puis
## expose suivant.
@export var buzz_out_delay: float = 4.4
## Points de l'orateur pour la premiere rose de chaque spectateur qui le touche, par expose.
@export var rose_points: int = 10
## Points pour avoir demasque le larpeur.
@export var found_larper_points: int = 400
## Points du larpeur pour chaque joueur qui ne l'a pas demasque.
@export var larper_fooled_points: int = 150
## Bonus du larpeur si moins de la moitie des autres l'ont demasque.
## 150 et 300 (au lieu de 300 et 500) : a 6 joueurs, une manche de larpeur parfaite vaut environ
## 1,6 fois une bonne manche normale (plus de 2 fois avant) : le tirage du larpeur decide moins du gagnant.
@export var larper_survive_bonus: int = 300
## (accomplice_mode) Points du larpeur, et du complice s'il est encore en jeu, a chaque vote
## qui rate le larpeur. larper_survive_bonus en plus s'il tient jusqu'au bout.
@export var accomplice_survive_points: int = 300
## (accomplice_mode) Points par reponse tapee pendant ANSWERS (colonne "Answers" des scores).
@export var answer_points: int = 10
## (accomplice_mode) Points du larpeur qui designe son complice (une fois par manche).
@export var accomplice_found_points: int = 300

@export_group("Hacks")
## Delai impose au larpeur entre deux hacks, quel que soit le hack.
## 10 : les hacks repartent de la console du larpeur (playtest du 2026-12-18 : la cle USB a
## brancher sur le routeur de la cible rendait chaque hack bien trop long a lancer).
@export var hack_global_cooldown: float = 10.0
## Le hack se declenche chez la victime apres un delai tire entre ces bornes (secondes) :
## elle ne peut pas relier l'effet a ce que faisait le larpeur a cet instant.
@export var hack_delay_min: float = 1.0
@export var hack_delay_max: float = 6.0
## Perte du Wi-Fi (pour le joueur hacke seul) : chance ajoutee par hack recu pendant la
## recherche, chance maximale, et delai apres le hack, en secondes. Voir Game._roll_wifi_drop.
@export var wifi_drop_chance_per_hack: float = 0.15
@export var wifi_drop_chance_max: float = 0.6
@export var wifi_drop_delay_min: float = 4.0
@export var wifi_drop_delay_max: float = 12.0
## Telephone du larpeur pendant les exposes : secondes de batterie, pour toute la manche, pour le
## tenir tourne et chercher son sujet sur son PC (Phone). Sans plafond, le larpeur qui passe
## dernier aurait plusieurs minutes de recherche, et celui qui passe en premier aucune.
@export var larper_phone_time: float = 60.0
## Temps entre deux melanges des codes entre les routeurs de la salle des serveurs (leur chrono).
@export_range(5.0, 120.0) var wifi_shuffle_time: float = 30.0
