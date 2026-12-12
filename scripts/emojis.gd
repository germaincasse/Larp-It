class_name Emojis
extends RefCounted
## Emojis des joueurs (OpenMoji, voir assets/emojis/CREDITS.md). Interface 2D : l'emoji
## entier, assets/emojis/<code>.png. Tetes 3D : yeux, sourcils et bouche seuls, sur fond
## transparent, assets/emojis/faces/<id>.png. "skin" est la couleur du visage dans l'emoji
## entier. Les noms sont en anglais (langue source) : les afficher avec tr().

const DEFAULT: String = "grin"

const FACES: Dictionary = {
	"grin": {"name": "Grin", "code": "1F600", "skin": Color("fcea2b")},
	"smile": {"name": "Smile", "code": "1F642", "skin": Color("fcea2b")},
	"cool": {"name": "Cool", "code": "1F60E", "skin": Color("fcea2b")},
	"nerd": {"name": "Nerd", "code": "1F913", "skin": Color("fcea2b")},
	"zany": {"name": "Zany", "code": "1F92A", "skin": Color("fcea2b")},
	"starstruck": {"name": "Star-struck", "code": "1F929", "skin": Color("fcea2b")},
	"eyeroll": {"name": "Eye roll", "code": "1F644", "skin": Color("fcea2b")},
	"smug": {"name": "Smug", "code": "1F608", "skin": Color("ea5a47")},
	"hot": {"name": "Hot", "code": "1F975", "skin": Color("ea5a47")},
	"cold": {"name": "Cold", "code": "1F976", "skin": Color("92d3f5")},
	"sick": {"name": "Sick", "code": "1F922", "skin": Color("b1cc33")},
	"clown": {"name": "Clown", "code": "1F921", "skin": Color("ffffff")},
}


## Identifiant valide : un id inconnu (profil ancien, paquet reseau trafique) devient DEFAULT.
static func valid(emoji_id: String) -> String:
	return emoji_id if FACES.has(emoji_id) else DEFAULT


static func texture(emoji_id: String) -> Texture2D:
	return load("res://assets/emojis/%s.png" % FACES[valid(emoji_id)]["code"])


## Traits du visage pour les tetes 3D (assets/shaders/emoji_head.gdshader).
static func face_texture(emoji_id: String) -> Texture2D:
	return load("res://assets/emojis/faces/%s.png" % valid(emoji_id))


static func skin(emoji_id: String) -> Color:
	return FACES[valid(emoji_id)]["skin"]


static func emoji_name(emoji_id: String) -> String:
	return FACES[valid(emoji_id)]["name"]


static func random() -> String:
	return FACES.keys().pick_random()
