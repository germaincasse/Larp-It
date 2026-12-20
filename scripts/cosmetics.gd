class_name Cosmetics
extends RefCounted
## Chapeaux et niveaux. Les noms sont en anglais (langue source) : les afficher avec tr().
## Les identifiants correspondent aux noeuds de chapeaux de
## l'avatar (res://scenes/world/avatar.tscn). A la fin d'une partie, le score donne de
## l'XP (Profile.add_xp) ; chaque chapeau se debloque a son niveau ("level").

enum Rarity { COMMON, UNCOMMON, RARE, LEGENDARY }

## Dans l'ordre de deblocage (c'est aussi l'ordre du choix de chapeau du lobby).
## Le bonnet de Noel est offert a tous des le niveau 1.
const HATS: Dictionary = {
	"santa": {"name": "Santa hat", "rarity": Rarity.RARE, "level": 1},
	"cap": {"name": "Cap", "rarity": Rarity.COMMON, "level": 2},
	"party": {"name": "Party hat", "rarity": Rarity.COMMON, "level": 3},
	"beanie": {"name": "Beanie", "rarity": Rarity.COMMON, "level": 4},
	"cone": {"name": "Traffic cone", "rarity": Rarity.COMMON, "level": 5},
	"headphones": {"name": "Headphones", "rarity": Rarity.COMMON, "level": 6},
	"hardhat": {"name": "Hard hat", "rarity": Rarity.COMMON, "level": 7},
	"chef": {"name": "Chef's toque", "rarity": Rarity.COMMON, "level": 8},
	"beret": {"name": "Beret", "rarity": Rarity.UNCOMMON, "level": 9},
	"pan": {"name": "Saucepan", "rarity": Rarity.UNCOMMON, "level": 10},
	"bunny": {"name": "Bunny ears", "rarity": Rarity.UNCOMMON, "level": 11},
	"propeller": {"name": "Propeller cap", "rarity": Rarity.UNCOMMON, "level": 12},
	"cowboy": {"name": "Cowboy hat", "rarity": Rarity.UNCOMMON, "level": 13},
	"duck": {"name": "Rubber duck", "rarity": Rarity.UNCOMMON, "level": 14},
	"graduate": {"name": "Graduation cap", "rarity": Rarity.UNCOMMON, "level": 15},
	"fez": {"name": "Fez", "rarity": Rarity.UNCOMMON, "level": 16},
	"captain": {"name": "Captain's cap", "rarity": Rarity.RARE, "level": 17},
	"pirate": {"name": "Pirate tricorn", "rarity": Rarity.RARE, "level": 18},
	"detective": {"name": "Detective cap", "rarity": Rarity.RARE, "level": 19},
	"mushroom": {"name": "Mushroom", "rarity": Rarity.RARE, "level": 20},
	"viking": {"name": "Viking helmet", "rarity": Rarity.RARE, "level": 21},
	"jester": {"name": "Jester hat", "rarity": Rarity.RARE, "level": 22},
	"witch": {"name": "Witch hat", "rarity": Rarity.RARE, "level": 23},
	"devil": {"name": "Devil horns", "rarity": Rarity.LEGENDARY, "level": 24},
	"wizard": {"name": "Wizard hat", "rarity": Rarity.LEGENDARY, "level": 25},
	"unicorn": {"name": "Unicorn horn", "rarity": Rarity.LEGENDARY, "level": 26},
	"tophat": {"name": "Top hat", "rarity": Rarity.LEGENDARY, "level": 27},
	"halo": {"name": "Halo", "rarity": Rarity.LEGENDARY, "level": 28},
	"crown": {"name": "Crown", "rarity": Rarity.LEGENDARY, "level": 29},
}

## XP totale pour atteindre chaque niveau : LEVEL_XP[0] = niveau 1. Une partie rapporte
## PLAY_XP plus son score (souvent 500 a 2000 points en 3 manches).
## Le palier 28000 (niveau 16, le fez) a ete insere entre deux paliers existants au lieu de
## decaler la courbe : un profil deja au-dela gagne un niveau et ne perd aucun chapeau.
const LEVEL_XP: PackedInt32Array = [
	0, 400, 1000, 1800, 2800, 4000, 5400, 7000, 8800, 10800, 13000, 15500, 18500, 22000, 26000, 28000,
	30500, 35500, 41000, 47000, 53500, 60500, 68000, 76000, 84500, 93500, 103000, 113000, 123500,
]
const PLAY_XP := 100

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


static func hat_name(hat_id: String) -> String:
	return str(HATS.get(hat_id, {}).get("name", "No hat"))


static func hat_rarity(hat_id: String) -> Rarity:
	return HATS.get(hat_id, {}).get("rarity", Rarity.COMMON)


## Niveau qui debloque le chapeau ("" = aucun chapeau, toujours permis ; inconnu = jamais).
static func hat_level(hat_id: String) -> int:
	if hat_id.is_empty():
		return 1
	return int(HATS.get(hat_id, {}).get("level", LEVEL_XP.size() + 1))


static func level_for_xp(xp: int) -> int:
	var level := 1
	while level < LEVEL_XP.size() and xp >= LEVEL_XP[level]:
		level += 1
	return level


## XP totale qu'il faut pour le niveau suivant, -1 au niveau maximum.
static func next_level_xp(level: int) -> int:
	return LEVEL_XP[level] if level < LEVEL_XP.size() else -1


## Chapeaux debloques en passant du niveau `from` (exclu) au niveau `to` (inclus).
static func hats_between(from: int, to: int) -> Array[String]:
	var hats: Array[String] = []
	for hat_id: String in HATS:
		if hat_level(hat_id) > from and hat_level(hat_id) <= to:
			hats.append(hat_id)
	return hats
