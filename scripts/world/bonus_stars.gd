class_name BonusStars
extends RefCounted
## Etoiles bonus de fin de partie (facon Mario Party) : l'hote compte des statistiques pendant
## toute la partie (Game.add_stat), puis tire PER_GAME etoiles au hasard parmi celles qu'au
## moins un joueur merite. Chacune rapporte POINTS a son ou ses gagnants (ex aequo compris).
## Revelees une par une sur l'ecran final (FinalUI).

const POINTS := 50
const PER_GAME := 3

## stat : cle comptee par l'hote. lowest : le plus petit gagne (sinon le plus grand, et il
## faut plus que 0). name, text : cles de traduction.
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
	{"id": "speedrunner", "stat": "talk_time", "lowest": true, "name": "Speedrunner", "text": "Shortest talks"},
	{"id": "filibuster", "stat": "talk_time", "name": "Filibuster", "text": "Longest talks"},
	{"id": "chatterbox", "stat": "voice", "name": "Chatterbox", "text": "Talked the most on voice chat"},
]


static func find(id: String) -> Dictionary:
	for def in DEFS:
		if def["id"] == id:
			return def
	return {}


## Gagnants d'une etoile : tous les joueurs a egalite en tete. Personne si la stat est a 0
## (pour "le plus grand") ou si tout le monde est a egalite (l'etoile ne dirait rien).
## `stats` : id du joueur -> { stat -> nombre }.
static func winners(def: Dictionary, stats: Dictionary, ids: Array[int]) -> Array[int]:
	var result: Array[int] = []
	if ids.size() < 2:
		return result
	var values := {}
	for id in ids:
		values[id] = float((stats.get(id, {}) as Dictionary).get(def["stat"], 0.0))
	var lowest := bool(def.get("lowest", false))
	var best: float = values.values().min() if lowest else values.values().max()
	if not lowest and best <= 0.0:
		return result
	for id in ids:
		if absf(float(values[id]) - best) < 0.01:
			result.append(id)
	if result.size() == ids.size():
		result.clear()
	return result


## Tire au plus PER_GAME etoiles parmi celles qui ont un gagnant :
## [{ "id": String, "winners": Array[int] }].
static func draw(stats: Dictionary, ids: Array[int]) -> Array:
	var candidates: Array = []
	for def in DEFS:
		var who := winners(def, stats, ids)
		if not who.is_empty():
			candidates.append({"id": def["id"], "winners": who})
	candidates.shuffle()
	return candidates.slice(0, PER_GAME)
