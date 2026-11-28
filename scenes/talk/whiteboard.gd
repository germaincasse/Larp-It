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

var _strokes: Array[Dictionary] = []  ## { "points": PackedVector2Array, "color": Color, "width": float }


func _ready() -> void:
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
	queue_redraw()


func clear() -> void:
	_strokes.clear()
	queue_redraw()


func _draw() -> void:
	for stroke in _strokes:
		var points: PackedVector2Array = stroke["points"]
		if points.is_empty():
			continue
		var color: Color = stroke["color"]
		var width: float = stroke["width"]
		var pixels := PackedVector2Array()
		pixels.resize(points.size())
		for i in points.size():
			pixels[i] = points[i] * size
		if pixels.size() >= 2:
			draw_polyline(pixels, color, width, true)
		# Bouts arrondis (et point isole pour un simple clic).
		draw_circle(pixels[0], width * 0.5, color)
		draw_circle(pixels[pixels.size() - 1], width * 0.5, color)
