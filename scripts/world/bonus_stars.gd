class_name BonusStars
extends RefCounted
## Etoiles bonus de fin de partie (facon Mario Party, "Bonus awards" a l'ecran) : l'hote compte des statistiques pendant
## toute la partie (Game.add_stat), puis tire PER_GAME etoiles au hasard parmi celles qu'au
## moins un joueur merite. Chacune rapporte POINTS a son ou ses gagnants (ex aequo compris).
## Revelees une par une sur l'ecran final (FinalUI), qui finit sur quelques autres stats (highlights).

const POINTS := 50
const PER_GAME := 3
## Stats montrees sous le podium, sans points a la cle.
const PER_ENDING := 4

## stat : cle comptee par l'hote. lowest : le plus petit gagne (sinon le plus grand, et il
## faut plus que 0). name, text : cles de traduction. seconds : duree d'une unite, pour une
## stat de temps.
const DEFS: Array[Dictionary] = [
	{"id": "crowd_favorite", "stat": "first_votes", "name": "Crowd Favorite", "text": "Most 1st-place votes"},
	{"id": "sherlock", "stat": "caught_larper", "name": "Sherlock", "text": "Caught the larper the most times"},
	{"id": "most_wanted", "stat": "suspected", "name": "Most Wanted", "text": "Accused the most while innocent"},
	{"id": "wrong_tree", "stat": "wrong_accusations", "name": "Wrong Tree", "text": "Accused innocent players the most"},
	{"id": "master_larper", "stat": "fooled_max", "name": "Master Larper", "text": "Fooled the most players in one round"},
	{"id": "hacker_supreme", "stat": "hacks_sent", "name": "Hacker Supreme", "text": "Sent the most hacks"},
	{"id": "punching_bag", "stat": "hacks_received", "name": "Punching Bag", "text": "Got hacked the most"},
	{"id": "sharpshooter", "stat": "head_hits", "name": "Sharpshooter", "text": "Most headshots with thrown objects"},
	{"id": "tomato_magnet", "stat": "speaker_hits", "name": "Tomato Magnet", "text": "Got hit the most on stage"},
	{"id": "hopeless_romantic", "stat": "roses", "name": "Hopeless Romantic", "text": "Threw the most roses"},
	{"id": "picasso", "stat": "ink", "name": "Picasso", "text": "Drew the most on the big screen"},
	{"id": "speedrunner", "stat": "talk_time", "seconds": 1.0, "lowest": true, "name": "Speedrunner", "text": "Shortest talks"},
	{"id": "filibuster", "stat": "talk_time", "seconds": 1.0, "name": "Filibuster", "text": "Longest talks"},
	{"id": "chatterbox", "stat": "voice", "seconds": 0.02, "name": "Chatterbox", "text": "Talked the most on voice chat"},
]


static func find(id: String) -> Dictionary:
	for def in DEFS:
		if def["id"] == id:
			return def
	return {}


## Gagnants d'une etoile : tous les joueurs a egalite en tete. Personne si la stat est a 0
## (pour "le plus grand") ou si tout le monde est a egalite (l'etoile ne dirait rien). Pour "le plus
## petit", une stat a 0 ne compte pas : un joueur absent a son expose n'a pas parle le moins longtemps.
## `stats` : id du joueur -> { stat -> nombre }.
static func winners(def: Dictionary, stats: Dictionary, ids: Array[int]) -> Array[int]:
	var result: Array[int] = []
	if ids.size() < 2:
		return result
	var lowest := bool(def.get("lowest", false))
	var values := {}
	for id in ids:
		var value := float((stats.get(id, {}) as Dictionary).get(def["stat"], 0.0))
		if value > 0.0 or not lowest:
			values[id] = value
	if values.is_empty():
		return result
	var best: float = values.values().min() if lowest else values.values().max()
	if not lowest and best <= 0.0:
		return result
	for id: int in values:
		if absf(float(values[id]) - best) < 0.01:
			result.append(id)
	if result.size() == values.size():
		result.clear()
	return result


## Toutes les etoiles qui ont un gagnant :
## [{ "id": String, "winners": Array[int], "value": float }] (value : la stat des gagnants).
static func awards(stats: Dictionary, ids: Array[int]) -> Array:
	var result: Array = []
	for def in DEFS:
		var who := winners(def, stats, ids)
		if not who.is_empty():
			result.append({"id": def["id"], "winners": who,
				"value": float((stats.get(who[0], {}) as Dictionary).get(def["stat"], 0.0))})
	return result


## Au plus PER_ENDING stats pour l'ecran de fin : le meilleur larpeur d'abord, puis au hasard,
## celles qui viennent d'etre recompensees (`starred`, de draw) seulement s'il en manque.
static func highlights(stats: Dictionary, ids: Array[int], starred: Array) -> Array:
	var rank := func(award: Dictionary) -> int:
		return 0 if award["id"] == "master_larper" else 2 if award in starred else 1
	var picked := awards(stats, ids)
	picked.shuffle()
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) < rank.call(b))
	return picked.slice(0, PER_ENDING)


## La stat d'un gagnant a l'ecran : "1:05" pour un temps, "x3" pour un compte. Rien pour le
## dessin : un nombre de points de trace ne dit rien.
static func value_text(def: Dictionary, value: float) -> String:
	if def.get("stat") == "ink":
		return ""
	if def.has("seconds"):
		var seconds := roundi(value * float(def["seconds"]))
		return "%d:%02d" % [seconds / 60, seconds % 60]
	return "x%d" % roundi(value)


## Tire au plus PER_GAME etoiles parmi celles qui ont un gagnant (voir awards).
static func draw(stats: Dictionary, ids: Array[int]) -> Array:
	var candidates := awards(stats, ids)
	candidates.shuffle()
	return candidates.slice(0, PER_GAME)
