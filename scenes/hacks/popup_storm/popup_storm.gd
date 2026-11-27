extends HackEffect
## Hack "Popups" : une rafale de fausses pubs s'ouvre sur le bureau de la victime.
##
## Certaines pubs esquivent la souris quand on vise leur croix, d'autres en ouvrent
## deux nouvelles quand on les ferme (sans depasser `max_total`). Le hack s'arrete
## quand la victime a tout ferme. Les textes des pubs se reglent dans la liste `ads`.

const AdPopup := preload("res://scenes/hacks/popup_storm/ad_popup.gd")

## Scene d'une pub (fenetre heritee de os_window.tscn).
@export var popup_scene: PackedScene
## Contenus possibles des pubs, tires au hasard.
@export var ads: Array[HackAdContent] = []
## Nombre de pubs de la rafale de depart.
@export var min_popups: int = 6
@export var max_popups: int = 10
## Plafond du nombre total de pubs ouvertes pendant le hack (multiplications comprises).
@export var max_total: int = 18
## Delai (secondes) entre deux pubs de la rafale.
@export var spawn_interval: float = 0.16
## Probabilite qu'une pub esquive la souris la premiere fois.
@export_range(0.0, 1.0) var dodge_chance: float = 0.4
## Probabilite qu'une pub en ouvre deux autres quand on la ferme.
@export_range(0.0, 1.0) var split_chance: float = 0.25

var _spawned := 0
var _queued := 0
var _open := 0


func _start() -> void:
	_queue_popups(rng.randi_range(min_popups, max_popups))


## Programme `count` pubs, ouvertes l'une apres l'autre.
func _queue_popups(count: int) -> void:
	count = mini(count, max_total - _spawned - _queued)
	if count <= 0:
		return
	_queued += count
	var tween := create_tween()
	for i in count:
		tween.tween_interval(spawn_interval)
		tween.tween_callback(_spawn_popup)


func _spawn_popup() -> void:
	_queued -= 1
	if ads.is_empty() or popup_scene == null:
		_check_done()
		return
	var popup := popup_scene.instantiate() as AdPopup
	add_child(popup)
	popup.show_ad(ads[rng.randi() % ads.size()])
	popup.rng = rng
	popup.dodges_left = 1 if rng.randf() < dodge_chance else 0
	popup.splits = rng.randf() < split_chance
	popup.move_to_random_spot(rng)
	popup.open()
	popup.closed.connect(_on_popup_closed.bind(popup))
	popup.split_requested.connect(func() -> void: _queue_popups(2))
	_spawned += 1
	_open += 1
	Sfx.play("popup", -2.0, rng.randf_range(0.9, 1.15))


func _on_popup_closed(popup: AdPopup) -> void:
	_open -= 1
	popup.queue_free()
	# La multiplication est programmee juste avant (signal split_requested) : on attend
	# la fin de la frame pour que `_queued` soit a jour avant de decider de s'arreter.
	_check_done.call_deferred()


func _check_done() -> void:
	if _open <= 0 and _queued <= 0:
		finish()
