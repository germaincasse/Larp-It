extends Control
## Ecran de chargement : une tete emoji qui se transforme en la suivante (elle tourne et
## retrecit en s'effacant, l'autre surgit avec un rebond), dans un anneau de chargement qui
## tourne en s'allongeant et se raccourcissant, a la couleur de la tete du moment.

## Temps sur une tete puis duree de la transformation, en secondes.
const HOLD := 0.45
const MORPH := 0.35
## Epaisseur de l'anneau et espace entre la tete et l'anneau, en part de la taille du spinner.
const RING_WIDTH := 0.043
const RING_GAP := 0.021  # les images OpenMoji ont deja une marge transparente
const TRACK_COLOR := Color(1.0, 1.0, 1.0, 0.08)

var _ids: Array = Emojis.FACES.keys()
var _faces: Array[Texture2D] = []
var _time := 0.0


func _ready() -> void:
	_ids.shuffle()
	for id: String in _ids:
		_faces.append(Emojis.texture(id))


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var side := minf(size.x, size.y)
	var ring := side * RING_WIDTH
	var radius := side / 2.0 - ring
	var step := int(_time / (HOLD + MORPH))
	var t := clampf((fmod(_time, HOLD + MORPH) - HOLD) / MORPH, 0.0, 1.0)  # 0 a l'arret, puis 0 -> 1
	var from := step % _ids.size()
	var to := (step + 1) % _ids.size()

	# Anneau : la tete avance vite, la queue suit plus ou moins : l'arc respire en tournant.
	var color := Emojis.skin(_ids[from]).lerp(Emojis.skin(_ids[to]), t)
	draw_arc(center, radius, 0.0, TAU, 96, TRACK_COLOR, ring, true)
	var start := _time * 4.5
	var sweep := lerpf(0.12, 0.72, 0.5 - 0.5 * cos(_time * 2.4)) * TAU
	draw_arc(center, radius, start, start + sweep, 64, color, ring, true)
	for angle in [start, start + sweep]:  # bouts arrondis
		draw_circle(center + Vector2.from_angle(angle) * radius, ring / 2.0, color, true, -1.0, true)

	# Tetes : l'ancienne tourne et retrecit en s'effacant, la nouvelle arrive avec un rebond.
	var face := (radius - side * RING_GAP) * 2.0
	var idle := 1.0 + 0.04 * sin(_time * 7.0)
	if t < 1.0:
		_face(center, face, from, (1.0 - 0.6 * t * t) * idle, t * 0.8, 1.0 - t)
	if t > 0.0:
		_face(center, face, to, lerpf(0.4, 1.0, _back_out(t)) * idle, (t - 1.0) * 0.8, t)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _face(center: Vector2, face: float, index: int, scale_by: float, turn: float, alpha: float) -> void:
	draw_set_transform(center, turn, Vector2.ONE * scale_by)
	draw_texture_rect(_faces[index], Rect2(Vector2.ONE * -face / 2.0, Vector2.ONE * face), false, Color(1.0, 1.0, 1.0, alpha))


## Courbe qui depasse un peu 1 avant de s'y poser (easeOutBack).
static func _back_out(t: float) -> float:
	const C1 := 1.70158
	return 1.0 + (C1 + 1.0) * pow(t - 1.0, 3.0) + C1 * pow(t - 1.0, 2.0)
