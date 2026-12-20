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
	# Choisis pour rester lisibles sans le disque jaune : rien ne tient a la couleur du visage.
	"joy": {"name": "Tears of joy", "code": "1F602", "skin": Color("fcea2b")},
	"hearts": {"name": "Heart eyes", "code": "1F60D", "skin": Color("fcea2b")},
	"tongue": {"name": "Tongue out", "code": "1F61D", "skin": Color("fcea2b")},
	"sob": {"name": "Sob", "code": "1F62D", "skin": Color("fcea2b")},
	"dizzy": {"name": "Dizzy", "code": "1F635-200D-1F4AB", "skin": Color("fcea2b")},
	"zipped": {"name": "Zipped", "code": "1F910", "skin": Color("fcea2b")},
	"money": {"name": "Money", "code": "1F911", "skin": Color("fcea2b")},
	"cursing": {"name": "Cursing", "code": "1F92C", "skin": Color("ea5a47")},
	"woozy": {"name": "Woozy", "code": "1F974", "skin": Color("fcea2b")},
	"disguise": {"name": "Disguise", "code": "1F978", "skin": Color("fcea2b")},
	"pleading": {"name": "Pleading", "code": "1F97A", "skin": Color("fcea2b")},
	"monocle": {"name": "Monocle", "code": "1F9D0", "skin": Color("fcea2b")},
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
