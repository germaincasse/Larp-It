class_name SlideDeck
extends RefCounted
## Diaporama de l'application Pointless du bureau. Une diapositive :
##   { "bg": index dans BACKGROUNDS, "transition": index dans TRANSITIONS (entree),
##     "zones": [ zone, ... ] }   (dans l'ordre d'empilement : la derniere devant)
## Une zone est placee librement, en fraction de la diapositive (Rect2 de 0 a 1) :
##   texte : { "kind": "text", "rect", "text", "size": index dans SIZES, "effect": index dans EFFECTS, "step", "enter" }
##   image : { "kind": "image", "rect", "image": adresse, "step", "enter" }
## "step" : quand elle apparait pendant l'expose, 0 avec la diapositive, 1 au premier clic de
## l'orateur, 2 au suivant... (plusieurs zones peuvent partager un clic ; toujours sans trou,
## voir compact_steps). "enter" : son entree, index dans ENTRANCES.
## Le joueur local garde le sien dans Game.slides (images : Game.slide_images, adresse -> JPEG).
## A son expose, il part chez tout le monde avec ses images ("jpg" a la place de "image"),
## sur l'ecran geant. En mode equipes, les coequipiers se partagent le meme diaporama (adresses seulement).
## Tout ce qui arrive du reseau repasse par clean : rien n'est cru tel quel.

## Une seule diapositive de 5 elements au plus, preparee pendant la recherche (retour du playtest
## 2026-12 : un diaporama entier prenait tout le temps de recherche).
const MAX_SLIDES := 1
const MAX_ZONES := 5
const MAX_TEXT := 300
## Images dans tout le diaporama, chacune MAX_IMAGE_BYTES au plus : 8 x 45 Ko, le diaporama
## d'expose tient dans un seul message (moins de 512 Ko, limite des messages Steam).
const MAX_IMAGES := 8
const MAX_IMAGE_BYTES := 45_000
const IMAGE_SIDE := 560
const IMAGE_QUALITY := 0.72
const MAX_URL := 2000
## Diapositive 16:9, comme la partie blanche de l'ecran geant (1920 x 840 moins la colonne).
const ASPECT := 16.0 / 9.0
## Plus petit cote d'une zone, en fraction de la diapositive.
const MIN_ZONE := 0.05

## Un seul fond clair : des blancs presque pareils ne se distinguent pas dans la palette.
const BACKGROUNDS: Array[Color] = [
	Color("FFFFFF"), Color("1B1E24"), Color("1E3A8A"), Color("0E7A36"), Color("C21F2C"), Color("6D28D9"),
]
## Taille du texte, en fraction de la hauteur de la diapositive.
const SIZES := ["Small", "Medium", "Large", "Huge"]
const SIZE_SCALE: Array[float] = [0.05, 0.075, 0.11, 0.17]
## Animations du texte (BBCode des RichTextLabel, sauf Typewriter : le texte s'ecrit lettre a lettre).
const EFFECTS := ["None", "Wave", "Shake", "Rainbow", "Pulse", "Tornado", "Typewriter"]
const TYPEWRITER := 6
const _EFFECT_TAGS := [
	"%s", "[wave amp=40 freq=4]%s[/wave]", "[shake rate=18 level=10]%s[/shake]",
	"[rainbow freq=0.25 sat=0.75 val=0.85]%s[/rainbow]", "[pulse freq=1.5 color=#ffffff55 ease=-2]%s[/pulse]",
	"[tornado radius=4 freq=2]%s[/tornado]", "%s",
]
## Entree de la diapositive a l'ecran.
const TRANSITIONS := ["None", "Fade", "Push", "Zoom", "Spin"]
## Entree d'une zone quand elle apparait (SlideView._enter).
const ENTRANCES := ["Appear", "Fade", "Fly in", "Zoom", "Pop", "Spin", "Fall"]


## Diapositive neuve : une zone de titre et une zone de texte, comme un vrai logiciel de presentation.
static func new_slide() -> Dictionary:
	return {"bg": 0, "transition": 1, "zones": [
		text_zone(Rect2(0.06, 0.07, 0.88, 0.2), 2), text_zone(Rect2(0.06, 0.33, 0.88, 0.6), 1),
	]}


static func text_zone(rect: Rect2, size: int = 1) -> Dictionary:
	return {"kind": "text", "rect": rect, "text": "", "size": size, "effect": 0, "step": 0, "enter": 0}


## Zone d'image a la forme de l'image (`ratio` : largeur / hauteur), au milieu de la diapositive.
static func image_zone(url: String, ratio: float) -> Dictionary:
	var size := Vector2(0.5 * ratio / ASPECT, 0.5)
	if size.x > 0.8:
		size *= 0.8 / size.x
	return {"kind": "image", "rect": clamp_rect(Rect2((Vector2.ONE - size) / 2.0, size)), "image": url, "step": 0, "enter": 0}


## Renumerote les clics des zones sans trou, dans le meme ordre : [0, 5, 5, 2] -> [0, 2, 2, 1].
static func compact_steps(zones: Array) -> void:
	var steps: Array[int] = []
	for zone: Dictionary in zones:
		if int(zone["step"]) > 0 and not int(zone["step"]) in steps:
			steps.append(int(zone["step"]))
	steps.sort()
	for zone: Dictionary in zones:
		zone["step"] = steps.find(int(zone["step"])) + 1


## Clics de l'orateur pour tout montrer sur la diapositive (0 : tout est la des le debut).
static func builds(slide: Dictionary) -> int:
	var most := 0
	for zone: Dictionary in slide["zones"]:
		most = maxi(most, int(zone["step"]))
	return most


## Ou mene un clic de l'orateur, depuis la diapositive `slide` avec `build` clics faits :
## `direction` 1, la zone suivante, puis la diapositive suivante ; -1, revient d'un clic, puis
## a la diapositive precedente toute montree. Vector2i(diapositive, clics).
static func next_position(deck: Array, slide: int, build: int, direction: int) -> Vector2i:
	if direction > 0 and build < builds(deck[slide]):
		return Vector2i(slide, build + 1)
	if direction > 0 and slide < deck.size() - 1:
		return Vector2i(slide + 1, 0)
	if direction < 0 and build > 0:
		return Vector2i(slide, build - 1)
	if direction < 0 and slide > 0:
		return Vector2i(slide - 1, builds(deck[slide - 1]))
	return Vector2i(slide, build)


## Zone ramenee dans la diapositive, jamais plus petite que MIN_ZONE.
static func clamp_rect(rect: Rect2) -> Rect2:
	var size := rect.size.clamp(Vector2.ONE * MIN_ZONE, Vector2.ONE)
	return Rect2(rect.position.clamp(Vector2.ZERO, Vector2.ONE - size), size)


## Texte lisible sur le fond `bg` : blanc sur les fonds sombres, encre sinon.
static func text_color(bg: int) -> Color:
	return Color.WHITE if BACKGROUNDS[clampi(bg, 0, BACKGROUNDS.size() - 1)].get_luminance() < 0.5 else Color("1B1E24")  # Office.INK (charge par Game : pas de class_name ici)


## Texte du joueur en BBCode avec l'effet choisi : ses "[" ne peuvent pas ouvrir de balise.
static func bbcode(text: String, effect: int) -> String:
	return _EFFECT_TAGS[clampi(effect, 0, _EFFECT_TAGS.size() - 1)] % text.replace("[", "[lb]")


## Relit un diaporama recu du reseau. `with_jpg` : celui d'un expose (une zone d'image porte
## "jpg", un JPEG), sinon celui d'un coequipier ("image", une adresse web). null s'il est
## invalide ; textes trop longs coupes, zones ramenees dans la diapositive.
static func clean(value: Variant, with_jpg: bool) -> Variant:
	if not value is Array or (value as Array).size() > MAX_SLIDES:
		return null
	var slides: Array = []
	var images := 0
	for entry: Variant in value:
		if not entry is Dictionary or not (entry as Dictionary).get("zones") is Array:
			return null
		var slide := entry as Dictionary
		var zones_in: Array = slide["zones"]
		if zones_in.size() > MAX_ZONES:
			return null
		var zones: Array = []
		for zone_in: Variant in zones_in:
			if not zone_in is Dictionary or not (zone_in as Dictionary).get("rect") is Rect2:
				return null
			var zone := zone_in as Dictionary
			var rect: Rect2 = zone["rect"]
			if not rect.is_finite():
				return null
			match zone.get("kind"):
				"text":
					zones.append({"kind": "text", "rect": clamp_rect(rect), "text": str(zone.get("text", "")).left(MAX_TEXT),
						"size": _index(zone.get("size"), SIZES.size()), "effect": _index(zone.get("effect"), EFFECTS.size())})
				"image":
					images += 1
					if with_jpg:
						var jpg: Variant = zone.get("jpg")
						if not jpg is PackedByteArray or (jpg as PackedByteArray).size() > MAX_IMAGE_BYTES:
							return null
						zones.append({"kind": "image", "rect": clamp_rect(rect), "jpg": jpg})
					else:
						# Le coequipier ne la telecharge que si Browser.is_shareable_url l'accepte (SlidesApp).
						var url := str(zone.get("image", ""))
						if url.length() > MAX_URL or not (url.begins_with("https://") or url.begins_with("http://")):
							return null
						zones.append({"kind": "image", "rect": clamp_rect(rect), "image": url})
				_:
					return null
			zones[-1]["step"] = _index(zone.get("step"), MAX_ZONES + 1)
			zones[-1]["enter"] = _index(zone.get("enter"), ENTRANCES.size())
		compact_steps(zones)
		slides.append({"bg": _index(slide.get("bg"), BACKGROUNDS.size()),
			"transition": _index(slide.get("transition"), TRANSITIONS.size()), "zones": zones})
	return slides if images <= MAX_IMAGES else null


static func _index(value: Variant, count: int) -> int:
	return clampi(value if value is int else 0, 0, count - 1)
