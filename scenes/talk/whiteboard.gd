class_name Whiteboard
extends Control
## Calque de dessin de l'ecran geant. L'orateur dessine en visant l'ecran : ses traits
## arrivent ici par le signal Game.whiteboard_stroke, chez lui comme chez les autres.
## Les points sont en coordonnees normalisees (0 a 1) pour etre independants de la taille.

## Couleurs des feutres, dans l'ordre des touches 1 a 8 : noir, rouge, bleu, vert, orange,
## violet, rose, turquoise. La barre de l'orateur (noeud Markers de stage_phase.tscn) doit
## avoir autant de pastilles.
const MARKER_COLORS: Array[Color] = [
	Color(0.08, 0.08, 0.1), Color(0.9, 0.12, 0.1), Color(0.1, 0.3, 0.9), Color(0.1, 0.65, 0.2),
	Color(1.0, 0.55, 0.05), Color(0.55, 0.25, 0.9), Color(1.0, 0.3, 0.65), Color(0.0, 0.72, 0.78),
]

## Lisere clair sous chaque trait, en pixels de chaque cote : le tableau couvre aussi la
## colonne sombre et l'image du sujet, ou un feutre noir ou bleu fonce disparaitrait. Sur le
## blanc du tableau, il ne se voit pas.
@export var halo_width: float = 3.0
@export var halo_color: Color = Color(1, 1, 1, 0.9)

## Dessin le plus fourni de chaque orateur de la manche (id -> { "strokes", "subject" }), pour les
## resultats : un tableau efface en plein expose (a la main, Quick Wipe...) n'y perd rien.
static var drawings: Dictionary = {}
## Les `drawings` de chaque manche de la partie, pour l'ecran de fin. Vide par Game au lobby.
## shortcut: garde sur chaque machine, un joueur revenu en cours de partie ne revoit que la
## suite ; a envoyer par l'hote si ca manque.
static var album: Array[Dictionary] = []

var _strokes: Array[Dictionary] = []  ## { "points": PackedVector2Array, "color": Color, "width": float }
## Epaisseur des traits de ce tableau. Vignette (thumbnail) si elle n'est pas de 1.
var _ink := 1.0


## Petite copie fixe du dessin d'un orateur, null s'il n'a rien dessine. `from` : une manche de
## l'album, sinon celle en cours.
static func thumbnail(player_id: int, height: float, from: Dictionary = drawings) -> Whiteboard:
	if not from.has(player_id):
		return null
	var copy := Whiteboard.new()
	copy._strokes = from[player_id]["strokes"]
	copy._ink = height / 840.0 * 2.0  # deux fois plus gras que l'ecran geant (840 px) : lisible en petit
	copy.halo_width = 0.0
	copy.custom_minimum_size = Vector2(height * 1920.0 / 840.0, height)
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy.clip_contents = true
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return copy


func _ready() -> void:
	if _ink != 1.0:
		return
	drawings = {}  # une salle par manche
	album.append(drawings)
	Game.whiteboard_stroke.connect(add_points)
	Game.whiteboard_cleared.connect(clear)


func add_points(points: PackedVector2Array, color_index: int, width: float, begins: bool) -> void:
	if begins or _strokes.is_empty():
		_strokes.append({
			"points": PackedVector2Array(),
			"color": MARKER_COLORS[posmod(color_index, MARKER_COLORS.size())],
			"width": width,
		})
	var stroke: Dictionary = _strokes.back()
	var stroke_points: PackedVector2Array = stroke["points"]
	stroke_points.append_array(points)
	stroke["points"] = stroke_points
	if _length(_strokes) >= _length(drawings.get(Game.speaker_id, {}).get("strokes", [])):
		drawings[Game.speaker_id] = {"strokes": _strokes.duplicate(), "subject": Game.speaker_subject}
	queue_redraw()


static func _length(strokes: Array) -> int:
	return strokes.reduce(func(sum: int, stroke: Dictionary) -> int: return sum + (stroke["points"] as PackedVector2Array).size(), 0)


func clear() -> void:
	_strokes.clear()
	queue_redraw()


## Tous les liseres d'abord, puis tous les traits : un nouveau trait ne vient pas mordre
## dans ceux qu'il croise.
func _draw() -> void:
	if _ink != 1.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
		draw_rect(Rect2(Vector2.ZERO, size), Office.RULE_LIGHT, false, 2.0)
	var drawn: Array[PackedVector2Array] = []
	for stroke in _strokes:
		var points: PackedVector2Array = stroke["points"]
		var pixels := PackedVector2Array()
		pixels.resize(points.size())
		for i in points.size():
			pixels[i] = points[i] * size
		drawn.append(pixels)
	if halo_width > 0.0:
		for i in _strokes.size():
			_draw_line(drawn[i], halo_color, float(_strokes[i]["width"]) + halo_width * 2.0)
	for i in _strokes.size():
		_draw_line(drawn[i], _strokes[i]["color"], maxf(float(_strokes[i]["width"]) * _ink, 1.0))


func _draw_line(pixels: PackedVector2Array, color: Color, width: float) -> void:
	if pixels.is_empty():
		return
	if pixels.size() >= 2:
		draw_polyline(pixels, color, width, true)
	# Bouts arrondis (et point isole pour un simple clic).
	draw_circle(pixels[0], width * 0.5, color)
	draw_circle(pixels[pixels.size() - 1], width * 0.5, color)
