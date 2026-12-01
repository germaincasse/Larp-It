class_name Achievements
extends RefCounted
## Succes Steam du jeu : noms d'API (ceux a creer dans Steamworks, onglet Stats & Achievements).
## Seule liste du jeu : SteamService.unlock_achievement refuse tout autre nom.
##
## Chaque machine debloque ses propres succes. Ce que seul l'hote sait (votes, coups, hacks)
## passe par Game._grant_achievement, qui l'envoie au joueur concerne et a lui seul.
## Icones : tools/build_achievement_icons.py -> art/steam/achievements/.

## "Mic Check" : Give your first talk.
const FIRST_TALK := "FIRST_TALK"
## "Clocked In" : Finish a game.
const FIRST_GAME := "FIRST_GAME"
## "Employee of the Month" : Win a game.
const WINNER := "WINNER"
## "Sherlock" : Name the larper in the vote.
const SHERLOCK := "SHERLOCK"
## "Master Larper" : As the larper, escape the room's vote.
const MASTER_LARPER := "MASTER_LARPER"
## "Script Kiddie" : Send 10 hacks in one game as the larper.
const HACKER := "HACKER"
## "Tomato Magnet" : Get hit 10 times during a single talk.
const TOMATO_MAGNET := "TOMATO_MAGNET"
## "Sharpshooter" : Hit a speaker in the head 5 times in one game.
const SHARPSHOOTER := "SHARPSHOOTER"
## "Visual Aid" : Draw on the giant screen during your talk.
const ARTIST := "ARTIST"
## "Hat Trick" : Reach level 5.
const HAT_COLLECTOR := "HAT_COLLECTOR"

const ALL: PackedStringArray = [FIRST_TALK, FIRST_GAME, WINNER, SHERLOCK, MASTER_LARPER,
	HACKER, TOMATO_MAGNET, SHARPSHOOTER, ARTIST, HAT_COLLECTOR]

## Niveau du profil (Profile.level) qui debloque HAT_COLLECTOR.
const HAT_LEVEL := 5

## Succes gagnes par une statistique comptee par l'hote (Game.add_stat) quand elle atteint
## `goal` pendant la partie, ou pendant un seul expose si `per_talk`.
const STAT_GOALS: Array[Dictionary] = [
	{"id": SHERLOCK, "stat": "caught_larper", "goal": 1},
	{"id": HACKER, "stat": "hacks_sent", "goal": 10},
	{"id": TOMATO_MAGNET, "stat": "speaker_hits", "goal": 10, "per_talk": true},
	{"id": SHARPSHOOTER, "stat": "speaker_head_hits", "goal": 5},
	{"id": ARTIST, "stat": "ink", "goal": 1},
]


## Succes que vaut la statistique `stat` a ces totaux (partie, expose en cours), "" sinon.
static func for_stat(stat: String, game_total: float, talk_total: float) -> String:
	for goal: Dictionary in STAT_GOALS:
		if goal["stat"] != stat:
			continue
		var total := talk_total if bool(goal.get("per_talk", false)) else game_total
		if total >= float(goal["goal"]):
			return str(goal["id"])
	return ""
