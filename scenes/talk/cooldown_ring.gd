class_name CooldownRing
extends Control
## Recharge du lancer, posee sur l'icone de l'objet choisi dans la barre des touches
## (StreamOverlay) : l'icone s'assombrit, un anneau se remplit autour, les secondes
## restantes au milieu. Dans la barre plutot qu'en flottant au-dessus : elle ne peut
## chevaucher aucun autre element de l'affichage, quelle que soit la situation.

## Rayon de l'anneau, en pixels (l'icone fait 40 : il deborde juste autour).
@export var radius: float = 24.0
## Taille des secondes restantes.
@export var font_size: int = 20
## Opacite de l'icone pendant la recharge : l'objet n'est pas encore pret.
@export_range(0.0, 1.0) var dimmed_alpha: float = 0.3

## Fin de la recharge (Time.get_ticks_msec) et sa duree totale, en ms.
var ready_at := 0
var total_ms := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply(false)


## Lance l'affichage d'une recharge. Une recharge de moins d'une seconde (Food Fight, en
## rafale) n'est pas montree : l'anneau clignoterait.
func start(until_msec: int, duration_ms: int) -> void:
	ready_at = until_msec
	total_ms = duration_ms
	_apply(_cooling())


func _cooling() -> bool:
	return total_ms >= 1000 and Time.get_ticks_msec() < ready_at


func _process(_delta: float) -> void:
	if not visible:
		return
	if not _cooling():
		_apply(false)
		return
	queue_redraw()


func _apply(cooling: bool) -> void:
	visible = cooling
	set_process(cooling)
	var icon := get_parent() as CanvasItem
	if icon != null:
		# self_modulate : seule l'icone palit, pas l'anneau (son enfant).
		icon.self_modulate.a = dimmed_alpha if cooling else 1.0


func _draw() -> void:
	if total_ms <= 0:
		return
	var center := size / 2.0
	var left := maxi(ready_at - Time.get_ticks_msec(), 0)
	var top := -PI / 2.0
	draw_arc(center, radius, 0.0, TAU, 64, Color(0, 0, 0, 0.5), 6.0, true)
	draw_arc(center, radius, top, top + TAU * (1.0 - float(left) / total_ms), 64, Color.WHITE, 3.5, true)
	var font := get_theme_default_font()
	var text := str(ceili(left / 1000.0))
	var at := Vector2(0.0, center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 5, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color.WHITE)
