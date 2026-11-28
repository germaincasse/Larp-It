extends HackEffect
## Hack "Modem 56K" (hack de page) : la connexion du PC retombe en 1998. Le contenu de
## la page disparait, puis revient bloc par bloc, du haut vers le bas, tres lentement
## (les textes s'ecrivent lettre par lettre). Un indicateur affiche le debit ridicule.
## Si la victime quitte la page et revient, le chargement recommence depuis le debut.

## Vitesse d'affichage des textes (caracteres par seconde).
@export var chars_per_second: float = 70.0
## Duree (secondes) d'affichage d'un bloc sans texte (image, ligne de resultat...).
@export var seconds_per_block: float = 1.6
## Pause (secondes) entre deux blocs, le temps que le modem "reflechisse".
@export var pause_between_blocks: float = 0.5
## Duree (secondes) du silence initial pendant que le modem se connecte.
@export var dial_duration: float = 2.5

## Blocs deja pris en charge, dans l'ordre d'arrivee : { block, text_label }
var _queue: Array[Dictionary] = []
var _known: Dictionary = {}  ## bloc -> vrai
var _current := -1
var _current_time := 0.0
var _current_duration := 0.0
var _pause_left := 0.0
var _time := 0.0

@onready var _speed_label: Label = %SpeedLabel
@onready var _progress_label: Label = %ProgressLabel
@onready var _led: Control = %Led


func _start() -> void:
	Sfx.play("modem_dialup")
	_pause_left = dial_duration
	_collect_blocks()


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	_time += delta
	# Des blocs peuvent apparaitre en retard (images) : on les cache aussi.
	_collect_blocks()
	_led.modulate.a = 1.0 if fmod(_time, 0.4) < 0.2 else 0.25
	if fmod(_time, 0.7) < delta:
		_speed_label.text = tr("56K: %s KB/s") % _decimal(rng.randf_range(1.6, 2.6))
	if _pause_left > 0.0:
		_pause_left -= delta
		_refresh_progress()
		return
	if _current >= 0 and _current < _queue.size():
		_current_time += delta
		var ratio := clampf(_current_time / maxf(_current_duration, 0.01), 0.0, 1.0)
		_show_partially(_queue[_current], ratio)
		if ratio >= 1.0:
			_current += 1
			_current_time = 0.0
			_pause_left = pause_between_blocks
			_begin_current()
	elif _current < 0:
		_current = 0
		_begin_current()
	_refresh_progress()
	if _current >= _queue.size() and _pause_left <= 0.0:
		finish()


func _begin_current() -> void:
	if _current >= _queue.size():
		return
	var entry := _queue[_current]
	var text_label := entry["text_label"] as RichTextLabel
	if text_label != null:
		_current_duration = maxf(text_label.get_total_character_count() / chars_per_second, 0.4)
	else:
		_current_duration = seconds_per_block


## Affiche un bloc en partie : les textes s'ecrivent, le reste apparait par paliers.
func _show_partially(entry: Dictionary, ratio: float) -> void:
	if not is_instance_valid(entry["block"]):
		return
	var block := entry["block"] as Control
	var text_label := entry["text_label"] as RichTextLabel
	if text_label != null:
		block.modulate.a = 1.0
		text_label.visible_ratio = ratio
	else:
		# Trois paliers, comme une image qui se charge par morceaux.
		block.modulate.a = floorf(ratio * 3.0) / 3.0 if ratio < 1.0 else 1.0


func _collect_blocks() -> void:
	var fresh: Array[Control] = []
	for block in browser.get_page_blocks():
		if not _known.has(block):
			fresh.append(block)
	if fresh.is_empty():
		return
	fresh.sort_custom(func(a: Control, b: Control) -> bool: return a.global_position.y < b.global_position.y)
	for block in fresh:
		_known[block] = true
		var text_label: RichTextLabel = null
		if block is PageBlock:
			text_label = (block as PageBlock).text_label
		block.modulate.a = 0.0
		if text_label != null:
			text_label.visible_ratio = 0.0
		_queue.append({"block": block, "text_label": text_label})


func _refresh_progress() -> void:
	var loaded := clampi(_current, 0, _queue.size())
	_progress_label.text = "%d / %d" % [loaded, _queue.size()]


func _cleanup() -> void:
	for entry in _queue:
		if not is_instance_valid(entry["block"]):
			continue
		(entry["block"] as Control).modulate.a = 1.0
		var text_label := entry["text_label"] as RichTextLabel
		if is_instance_valid(text_label):
			text_label.visible_ratio = 1.0


## Nombre a une decimale : point en anglais et langues asiatiques, virgule ailleurs.
func _decimal(value: float) -> String:
	var text := String.num(value, 1)
	if not TranslationServer.get_locale().left(2) in ["en", "zh", "ja", "ko"]:
		text = text.replace(".", ",")
	return text
