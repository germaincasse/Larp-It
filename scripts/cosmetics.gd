class_name Cosmetics
extends RefCounted
## Chapeaux a debloquer. Les noms sont en anglais (langue source) : les afficher avec tr().
## Les identifiants correspondent aux noeuds de chapeaux de
## l'avatar (res://scenes/world/avatar.tscn). A la fin d'une partie, chaque joueur
## gagne un chapeau au hasard : mieux il est classe, plus il a de chances d'en avoir un rare.

enum Rarity { COMMON, UNCOMMON, RARE, LEGENDARY }

const HATS: Dictionary = {
	"cap": {"name": "Cap", "rarity": Rarity.COMMON},
	"party": {"name": "Party hat", "rarity": Rarity.COMMON},
	"cone": {"name": "Traffic cone", "rarity": Rarity.COMMON},
	"headphones": {"name": "Headphones", "rarity": Rarity.UNCOMMON},
	"pan": {"name": "Saucepan", "rarity": Rarity.UNCOMMON},
	"propeller": {"name": "Propeller cap", "rarity": Rarity.UNCOMMON},
	"tophat": {"name": "Top hat", "rarity": Rarity.RARE},
	"crown": {"name": "Crown", "rarity": Rarity.LEGENDARY},
}

const RARITY_NAMES: Dictionary = {
	Rarity.COMMON: "common",
	Rarity.UNCOMMON: "uncommon",
	Rarity.RARE: "rare",
	Rarity.LEGENDARY: "legendary",
}

const RARITY_COLORS: Dictionary = {
	Rarity.COMMON: Color("9aa0a6"),
	Rarity.UNCOMMON: Color("3fbf5f"),
	Rarity.RARE: Color("3d8bff"),
	Rarity.LEGENDARY: Color("ffb020"),
}

## Poids de chaque rarete pour le premier du classement et pour le dernier.
## Les joueurs entre les deux ont un melange proportionnel a leur place.
const WEIGHTS_FIRST: Dictionary = {Rarity.COMMON: 20, Rarity.UNCOMMON: 35, Rarity.RARE: 30, Rarity.LEGENDARY: 15}
const WEIGHTS_LAST: Dictionary = {Rarity.COMMON: 70, Rarity.UNCOMMON: 24, Rarity.RARE: 5, Rarity.LEGENDARY: 1}


static func hat_name(hat_id: String) -> String:
	return str(HATS.get(hat_id, {}).get("name", "No hat"))


static func hat_rarity(hat_id: String) -> Rarity:
	return HATS.get(hat_id, {}).get("rarity", Rarity.COMMON)


## Tire le chapeau gagne. `rank` : 0 pour le premier. `owned` : chapeaux deja possedes,
## evites tant qu'il reste du neuf dans la rarete tiree.
static func roll_reward(rank: int, player_count: int, owned: PackedStringArray) -> String:
	var t := 0.0 if player_count <= 1 else clampf(float(rank) / float(player_count - 1), 0.0, 1.0)
	var total := 0.0
	var weights := {}
	for rarity: Rarity in WEIGHTS_FIRST:
		weights[rarity] = lerpf(float(WEIGHTS_FIRST[rarity]), float(WEIGHTS_LAST[rarity]), t)
		total += weights[rarity]
	var roll := randf() * total
	var picked := Rarity.COMMON
	for rarity: Rarity in weights:
		roll -= weights[rarity]
		if roll <= 0.0:
			picked = rarity
			break
	var pool: Array[String] = []
	var fresh: Array[String] = []
	for hat_id: String in HATS:
		if HATS[hat_id]["rarity"] == picked:
			pool.append(hat_id)
			if hat_id not in owned:
				fresh.append(hat_id)
	return (fresh if not fresh.is_empty() else pool).pick_random()
