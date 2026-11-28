class_name Items
extends RefCounted
## Objets a trouver dans l'aile de bureaux (OfficeWing) pendant la recherche, puis a utiliser
## pendant les exposes (sauf la cle USB, qui se branche sur le PC pendant la recherche).
## Les regles d'utilisation sont appliquees par l'hote (Game) ; les effets par chaque scene.

const GOLDEN_GUN := &"golden_gun"
const BOWLING_BALL := &"bowling_ball"
const STAPLER := &"stapler"
const HELIUM := &"helium"
const SF6 := &"sf6"
const USB := &"usb"
const SPEAKER := &"speaker"

## Nombre d'objets qu'un joueur peut porter en meme temps (touches 5 a 8 pendant les exposes).
const CAPACITY := 4

## name : nom affiche (cle de traduction). weight : chances d'apparaitre (plus c'est grand,
## plus c'est courant). max : exemplaires au plus par manche (0 = pas de limite).
const DEFS := {
	GOLDEN_GUN: {"name": "Golden gun", "weight": 1.0, "max": 1},
	BOWLING_BALL: {"name": "Bowling ball", "weight": 5.0, "max": 0},
	STAPLER: {"name": "Stapler", "weight": 5.0, "max": 0},
	HELIUM: {"name": "Helium bottle", "weight": 4.0, "max": 0},
	SF6: {"name": "Sulfur hexafluoride", "weight": 4.0, "max": 0},
	USB: {"name": "USB stick", "weight": 0.7, "max": 1},
	SPEAKER: {"name": "Speaker", "weight": 2.0, "max": 1},
}

## Effets (en secondes, sauf mention).
const GUN_STUN := 5.0
const BOWLING_STUN := 3.0
## Nombre d'appuis sur Espace pour se decoller d'une agrafe.
const STAPLE_PRESSES := 15
const GAS_TIME := 20.0
const HELIUM_PITCH := 1.6
const SF6_PITCH := 0.65
const USB_TIME := 5.0
const SPEAKER_TIME := 90.0
## Portee des objets qu'on pointe sur quelqu'un, en metres.
const GUN_RANGE := 40.0
const CLOSE_RANGE := 6.0


static func is_item(id: StringName) -> bool:
	return DEFS.has(id)


static func display_name(id: StringName) -> String:
	return str(DEFS.get(id, {}).get("name", String(id)))


static func icon(id: StringName) -> Texture2D:
	return load("res://assets/icons/items/%s.svg" % id) as Texture2D


static func model(id: StringName) -> PackedScene:
	return load("res://assets/models/item_%s.glb" % id) as PackedScene


## Tire au hasard un objet selon les poids, en respectant les maximums deja atteints.
static func pick(rng: RandomNumberGenerator, counts: Dictionary) -> StringName:
	var pool: Array[StringName] = []
	var total := 0.0
	for id: StringName in DEFS:
		var limit := int(DEFS[id]["max"])
		if limit > 0 and int(counts.get(id, 0)) >= limit:
			continue
		pool.append(id)
		total += float(DEFS[id]["weight"])
	var roll := rng.randf() * total
	for id in pool:
		roll -= float(DEFS[id]["weight"])
		if roll <= 0.0:
			return id
	return pool.back()


## Identifiant d'une video YouTube tire d'un lien (ou d'un identifiant colle tel quel),
## "" si ce n'en est pas un. Seul cet identifiant circule sur le reseau, jamais l'adresse.
static func youtube_id(text: String) -> String:
	var regex := RegEx.create_from_string(
		"(?:youtu\\.be/|youtube(?:-nocookie)?\\.com/(?:watch\\?(?:.*&)?v=|embed/|shorts/|live/))([A-Za-z0-9_-]{11})")
	var found := regex.search(text.strip_edges())
	if found != null:
		return found.get_string(1)
	var bare := RegEx.create_from_string("^[A-Za-z0-9_-]{11}$")
	return text.strip_edges() if bare.search(text.strip_edges()) != null else ""
