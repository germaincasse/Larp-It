extends HackEffect
## Hack "Jumpscare" : rien ne se passe pendant une a trois secondes (la victime croit
## que le hack a rate), puis un detail de tableau de Goya surgit en plein ecran avec un
## cri et un tremblement d'ecran, pendant un peu plus d'une seconde.

## Delai (secondes) avant l'apparition, tire au hasard entre les deux.
@export var min_delay: float = 1.0
@export var max_delay: float = 3.0
## Duree (secondes) de l'apparition.
@export var scare_duration: float = 1.2
## Duree (secondes) du fondu de sortie.
@export var fade_duration: float = 0.15
## Amplitude (pixels) du tremblement de l'image et du bureau.
@export var shake_strength: float = 33.0

var _shaking := false

@onready var _scare: Control = %Scare
@onready var _image: TextureRect = %Image
@onready var _flash: ColorRect = %Flash


func _start() -> void:
	_scare.visible = false
	var tween := create_tween()
	tween.tween_interval(rng.randf_range(min_delay, max_delay))
	tween.tween_callback(_show_scare)
	tween.tween_interval(scare_duration)
	tween.tween_property(_scare, "modulate:a", 0.0, fade_duration)
	tween.tween_callback(finish)


func _show_scare() -> void:
	_scare.visible = true
	# Pendant l'apparition, plus aucun clic ne passe.
	mouse_filter = Control.MOUSE_FILTER_STOP
	_shaking = true
	_image.offset_transform_enabled = true
	desktop.offset_transform_enabled = true
	Sfx.play("jumpscare", 2.0)
	_flash.color.a = 1.0
	var flash := create_tween()
	flash.tween_property(_flash, "color:a", 0.0, 0.25)


func _process(_delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	if not _shaking:
		return
	var offset := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * shake_strength
	_image.offset_transform_position = offset
	desktop.offset_transform_position = -offset * 0.5
	# Teinte rouge qui pulse, pour l'ambiance.
	_image.modulate = Color(1.0, 0.75 + 0.25 * rng.randf(), 0.75 + 0.25 * rng.randf())


func _cleanup() -> void:
	desktop.offset_transform_position = Vector2.ZERO
	desktop.offset_transform_enabled = false
