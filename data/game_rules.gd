class_name GameRules
extends Resource
## Reglages d'une partie : durees et bareme. Editable dans l'inspecteur
## (res://data/game_rules.tres). Les durees sont en secondes.

@export_group("Partie")
## Nombre de manches d'une partie.
@export_range(1, 10) var rounds: int = 3
## Nombre minimum de joueurs pour lancer.
@export_range(2, 8) var min_players: int = 2
## Avant chaque manche, chacun ecrit un sujet, donne au hasard a un autre joueur.
@export var player_topics: bool = false

@export_group("Durees (secondes)")
## Temps pour ecrire son sujet (mode player_topics).
@export var write_time: float = 40.0
## Annonce du theme et des roles.
@export var intro_time: float = 7.5
## Phase de recherche sur les PC.
@export var research_time: float = 180.0
## Temps laisse au larpeur a la fin de la recherche (avec Wikipedia).
@export var larper_window: float = 30.0
## Annonce de l'orateur suivant (et roue des evenements, TalkEvents).
@export var talk_intro_time: float = 7.0
## Duree d'un expose.
@export var talk_time: float = 90.0
## Temps pour voter.
@export var vote_time: float = 60.0
## Affichage des resultats avant de passer automatiquement a la suite.
@export var results_time: float = 40.0

@export_group("Bareme")
## Points donnes a un expose classe 1er, 2e, 3e par un votant. La derniere place n'est pas
## un bouton du vote : c'est celle du joueur que le votant designe comme larpeur.
@export var rank_points: Array[int] = [300, 200, 100]
## Buzzers : l'orateur gagne ces points par seconde d'expose, pour chaque spectateur qui
## n'a pas encore buzze (en plus du vote).
@export var buzz_points_per_second: float = 1.0
## Quand tout le public a buzze : lumieres rouges pendant ces secondes, puis expose suivant.
@export var buzz_out_delay: float = 7.0
## Points pour avoir demasque le larpeur.
@export var found_larper_points: int = 400
## Points du larpeur pour chaque joueur qui ne l'a pas demasque.
@export var larper_fooled_points: int = 300
## Bonus du larpeur si moins de la moitie des autres l'ont demasque.
@export var larper_survive_bonus: int = 500

@export_group("Hacks")
## Delai impose au larpeur entre deux hacks, quel que soit le hack.
@export var hack_global_cooldown: float = 4.0
