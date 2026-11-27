extends HackEffect
## Hack "Wizz" : comme sur la messagerie de 2005, tout le bureau de la victime tremble
## violemment trois fois, et une petite fenetre de conversation du larpeur affiche
## "WIZZ !" (pas plus de texte : consigne de Germain). La fenetre disparait toute
## seule apres quelques secondes (ou quand la victime la ferme).

## Nombre de secousses.
@export var shake_count: int = 3
## Duree (secondes) d'une secousse.
@export var shake_duration: float = 0.45
## Pause (secondes) entre deux secousses.
@export var shake_pause: float = 0.25
## Amplitude maximale (pixels) du deplacement du bureau.
@export var shake_strength: float = 39.0
## Inclinaison maximale (degres) du bureau pendant la secousse.
@export var shake_tilt_degrees: float = 1.2
## Duree (secondes) pendant laquelle la fenetre reste affichee apres les secousses.
@export var window_duration: float = 6.0

var _shake_left := 0.0

@onready var _window: OsWindow = %WizzWindow


func _start() -> void:
	_window.open()
	_window.closed.connect(finish)
	desktop.offset_transform_enabled = true
	var tween := create_tween()
	for i in shake_count:
		tween.tween_callback(_begin_shake)
		tween.tween_interval(shake_duration + shake_pause)
	tween.tween_interval(window_duration)
	tween.tween_callback(finish)


func _begin_shake() -> void:
	_shake_left = shake_duration
	Sfx.play("wizz")


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	if _shake_left <= 0.0:
		return
	_shake_left -= delta
	if _shake_left <= 0.0:
		_reset_desktop()
		return
	# La secousse est plus forte au debut et s'amortit jusqu'a la fin.
	var power := _shake_left / shake_duration
	desktop.offset_transform_position = Vector2(
		rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake_strength * power
	desktop.offset_transform_rotation = deg_to_rad(rng.randf_range(-1.0, 1.0) * shake_tilt_degrees * power)


func _cleanup() -> void:
	_reset_desktop()
	desktop.offset_transform_enabled = false


func _reset_desktop() -> void:
	desktop.offset_transform_position = Vector2.ZERO
	desktop.offset_transform_rotation = 0.0
