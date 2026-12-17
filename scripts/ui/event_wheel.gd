class_name EventWheel
extends Control
## Roue des evenements (TalkEvents) a l'annonce de la manche et sur la carte d'un expose : elle tourne puis
## s'arrete sous le repere du haut, sur l'evenement tire par l'hote. Dessinee en code.

signal stopped(index: int)

## Tours complets avant de s'arreter.
const TURNS := 5
const FONT_SIZE := 19
## Faux : parts sans leur nom (petite roue de la carte d annonce, le nom tire est a cote).
var show_labels := true

## Rotation de la roue, en radians.
var angle := 0.0:
	set(value):
		angle = value
		_tick()
		queue_redraw()
var _segment := -1
var _tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(380, 380)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Fait tourner la roue pendant `duration` secondes jusqu'a l'evenement `index` (dans DEFS).
func spin_to(index: int, duration: float) -> void:
	if _tween != null:
		_tween.kill()
	var step := TAU / _slots().size()
	var slot := maxi(_slots().find(index), 0)
	# La part i commence a angle + i * step ; son milieu (un peu au hasard) vient sous le repere (-PI/2).
	var land := fposmod(-PI / 2.0 - (slot + 0.5 + randf_range(-0.3, 0.3)) * step, TAU)
	angle = 0.0
	_tween = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "angle", land + TAU * TURNS, maxf(duration, 0.1))
	_tween.tween_callback(func() -> void: stopped.emit(index))


## Montre directement la part `index` sous le repere, sans tourner (deja tiree pour la manche).
func show_at(index: int) -> void:
	if _tween != null:
		_tween.kill()
	angle = fposmod(-PI / 2.0 - (maxi(_slots().find(index), 0) + 0.5) * TAU / _slots().size(), TAU)
	stopped.emit(index)


## La part sous le repere : un petit clic a chaque changement, pendant que la roue tourne.
func _tick() -> void:
	var step := TAU / _slots().size()
	var under := int(fposmod(-PI / 2.0 - angle, TAU) / step)
	if under != _segment:
		_segment = under
		if _tween != null and _tween.is_running():
			Sfx.play("ui_click", -10.0)


func _draw() -> void:
	var slots := _slots()
	var count := slots.size()
	var step := TAU / count
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 14.0
	var font := get_theme_default_font()
	for i in count:
		var from := angle + i * step
		var points := PackedVector2Array([center])
		for k in 25:
			points.append(center + Vector2.from_angle(from + step * k / 24.0) * radius)
		draw_colored_polygon(points, TalkEvents.DEFS[slots[i]]["color"])
		draw_line(center, center + Vector2.from_angle(from) * radius, Color.WHITE, 3.0, true)
		# Texte le long du rayon ; retourne sur la moitie gauche pour ne jamais etre a l'envers.
		if not show_labels:
			continue
		var mid := from + step / 2.0
		var flip := cos(mid) < 0.0
		draw_set_transform(center, mid + (PI if flip else 0.0))
		draw_string(font, Vector2(-radius * 0.96 if flip else radius * 0.19, FONT_SIZE * 0.35),
			tr(TalkEvents.DEFS[slots[i]]["name"]), HORIZONTAL_ALIGNMENT_RIGHT if flip else HORIZONTAL_ALIGNMENT_LEFT,
			radius * 0.77, FONT_SIZE, Color.WHITE)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_arc(center, radius, 0.0, TAU, 96, Color.WHITE, 5.0, true)
	draw_circle(center, radius * 0.13, Color.WHITE)
	# Repere fixe en haut, pointe vers le centre.
	var top := center - Vector2(0.0, radius)
	var marker := PackedVector2Array([top + Vector2(0, 26), top + Vector2(-18, -12), top + Vector2(18, -12)])
	draw_colored_polygon(marker, Color(0.08, 0.08, 0.12))
	draw_polyline(marker + PackedVector2Array([marker[0]]), Color.WHITE, 3.0, true)


## Les evenements sur la roue cette manche (Game.wheel_events), dans l'ordre des parts.
func _slots() -> Array[int]:
	if not Game.wheel_events.is_empty():
		return Game.wheel_events
	var all: Array[int] = []
	all.assign(range(TalkEvents.DEFS.size()))
	return all
