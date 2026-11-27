extends HackEffect
## Hack "Pate Clicker" : une fausse pub plein ecran bloque le PC : "Clique 40 fois !"
## sur un pate. Le pate saute un peu a chaque clic, un "+1" s'envole, le compteur
## monte, et au bout de `clicks_needed` clics la pub disparait. Tres peu de texte
## (consigne de Germain) : le logo, la consigne et le compteur, rien d'autre.

## Nombre de clics a faire.
@export var clicks_needed: int = 40
## Distance maximale (pixels) dont le pate se deplace a chaque clic.
@export var hop_distance: float = 105.0
## Duree (secondes) du saut du pate.
@export var hop_duration: float = 0.18
## Inclinaison maximale (degres) du pate a chaque clic.
@export var wobble_degrees: float = 14.0
## Petit texte qui s'envole a chaque clic (scene instanciee).
@export var plus_one_scene: PackedScene
## Delai (secondes) avant la fermeture une fois le compte atteint.
@export var success_delay: float = 1.0

var _clicks := 0
var _hop_tween: Tween

@onready var _arena: Control = %Arena
@onready var _pate: TextureButton = %Pate
@onready var _counter: Label = %Counter
@onready var _instructions: Label = %Instructions


func _start() -> void:
	_pate.pivot_offset = _pate.size / 2.0
	_pate.pressed.connect(_on_pate_pressed)
	_instructions.text = tr("Click %d times!") % clicks_needed
	_refresh()


func _on_pate_pressed() -> void:
	if _clicks >= clicks_needed:
		return
	_clicks += 1
	Sfx.play("clicker_pop", -2.0, rng.randf_range(0.9, 1.2))
	_spawn_plus_one()
	_hop()
	_refresh()
	if _clicks >= clicks_needed:
		_instructions.text = tr("Thanks!")
		var tween := create_tween()
		tween.tween_interval(success_delay)
		tween.tween_callback(finish)


## Le pate saute vers un point proche, sans sortir de sa zone.
func _hop() -> void:
	var limit := (_arena.size - _pate.size).max(Vector2.ZERO)
	var target := _pate.position + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * hop_distance
	target = target.clamp(Vector2.ZERO, limit)
	if _hop_tween != null:
		_hop_tween.kill()
	_hop_tween = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(_pate, "position", target, hop_duration)
	_hop_tween.tween_property(_pate, "rotation", deg_to_rad(rng.randf_range(-wobble_degrees, wobble_degrees)), hop_duration)


func _spawn_plus_one() -> void:
	if plus_one_scene == null:
		return
	var label := plus_one_scene.instantiate() as Control
	_arena.add_child(label)
	label.position = _pate.position + Vector2(_pate.size.x * rng.randf_range(0.2, 0.7), 0.0)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 90.0, 0.6).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.2)
	tween.chain().tween_callback(label.queue_free)


func _refresh() -> void:
	_counter.text = "%d / %d" % [_clicks, clicks_needed]
