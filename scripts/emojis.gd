class_name Emojis
extends RefCounted
## Tetes emoji des avatars (OpenMoji, assets/emojis/<code>.png, voir CREDITS.md).
## "skin" est la couleur du fond du visage dans l'image : l'avatar la remplace par la
## couleur du joueur (assets/shaders/emoji_head.gdshader). Les noms sont en anglais
## (langue source) : les afficher avec tr().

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


static func skin(emoji_id: String) -> Color:
	return FACES[valid(emoji_id)]["skin"]


static func emoji_name(emoji_id: String) -> String:
	return FACES[valid(emoji_id)]["name"]


static func random() -> String:
	return FACES.keys().pick_random()
