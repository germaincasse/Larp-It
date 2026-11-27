extends HackEffect
## Hack "Keygen" : un faux generateur de cle pirate, aux couleurs qui clignotent et
## avec sa musique, bloque l'ecran. "Recopie la cle" : la victime doit recopier UN
## seul code de 5 caracteres dont les lettres gigotent. Tant que le code n'est pas bon,
## le PC reste bloque. La musique s'arrete a la fin.
## La longueur du code suit le nombre de lettres posees dans la scene (noeud KeyLetters).
## Tres peu de texte (consigne de Germain) : une erreur fait trembler et rougir les
## cases, la bonne cle les fait passer au vert.

## Caracteres possibles de la cle (sans les lettres faciles a confondre : 0/O, 1/I/L).
@export var key_alphabet: String = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
## Amplitude (pixels) du gigotement vertical des lettres.
@export var wiggle_height: float = 9.0
## Inclinaison maximale (degres) des lettres.
@export var wiggle_degrees: float = 14.0
## Vitesse du gigotement (oscillations par seconde, a peu pres).
@export var wiggle_speed: float = 1.6
## Delai (secondes) avant la fermeture une fois la cle acceptee.
@export var success_delay: float = 1.2

var _key := ""
var _time := 0.0
var _solved := false

@onready var _letters: Array[Node] = %KeyLetters.get_children()
@onready var _inputs: Array[LineEdit] = [%Input1 as LineEdit]
@onready var _activate: Button = %ActivateButton
@onready var _title: Label = %KeygenTitle
@onready var _frame: PanelContainer = %KeygenFrame
@onready var _inputs_row: Control = %Inputs


func _start() -> void:
	_key = ""
	for node in _letters:
		var letter := node as Label
		if letter == null or letter.text == "-":
			continue
		var character := key_alphabet[rng.randi() % key_alphabet.length()]
		_key += character
		letter.text = character
		letter.offset_transform_enabled = true
	for i in _inputs.size():
		var field := _inputs[i]
		field.text_changed.connect(_on_text_changed.bind(i))
		field.text_submitted.connect(func(_text: String) -> void: _try_key())
		field.gui_input.connect(_on_field_input.bind(i))
	_activate.pressed.connect(_try_key)
	_inputs[0].grab_focus.call_deferred()
	Sfx.play_loop("keygen_loop", -4.0)


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	_time += delta
	# Les couleurs tournent en boucle, comme tout bon keygen de 2004.
	var hue := fmod(_time * 0.35, 1.0)
	_title.modulate = Color.from_hsv(hue, 0.7, 1.0)
	_frame.self_modulate = Color.from_hsv(fmod(hue + 0.5, 1.0), 0.8, 1.0)
	var index := 0
	for node in _letters:
		var letter := node as Label
		if letter == null or letter.text == "-":
			continue
		var phase := _time * wiggle_speed * TAU + index * 0.9
		letter.offset_transform_position = Vector2(0.0, sin(phase) * wiggle_height)
		letter.offset_transform_rotation = deg_to_rad(sin(phase * 1.3 + 1.0) * wiggle_degrees)
		letter.modulate = Color.from_hsv(fmod(hue + index * 0.05, 1.0), 0.5, 1.0)
		index += 1


## Met en majuscules, retire les caracteres interdits, et passe au groupe suivant
## quand celui-ci est plein.
func _on_text_changed(text: String, field_index: int) -> void:
	var field := _inputs[field_index]
	var clean := ""
	for character in text.to_upper():
		if key_alphabet.contains(character) or character == "0" or character == "O" or character == "1" or character == "I" or character == "L":
			clean += character
	clean = clean.left(5)
	if clean != text:
		field.text = clean
		field.caret_column = clean.length()
	if clean.length() >= 5 and field_index < _inputs.size() - 1:
		_inputs[field_index + 1].grab_focus()
	Sfx.play("ui_click", -12.0, rng.randf_range(0.9, 1.3))


## Retour arriere dans un groupe vide : on revient au groupe precedent.
func _on_field_input(event: InputEvent, field_index: int) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_BACKSPACE:
		return
	if _inputs[field_index].text.is_empty() and field_index > 0:
		var previous := _inputs[field_index - 1]
		previous.grab_focus()
		previous.caret_column = previous.text.length()


func _try_key() -> void:
	if _solved:
		return
	var typed := ""
	for field in _inputs:
		typed += field.text
	if typed == _key:
		_solved = true
		Sfx.stop_loop("keygen_loop")
		Sfx.play("captcha_ok")
		_inputs_row.modulate = Color(0.4, 1.0, 0.4)
		var tween := create_tween()
		tween.tween_interval(success_delay)
		tween.tween_callback(finish)
		return
	Sfx.play("ui_error")
	_flash_error()


func _cleanup() -> void:
	Sfx.stop_loop("keygen_loop")


## Mauvaise cle : les cases tremblent et rougissent un instant (pas de message a lire).
func _flash_error() -> void:
	_inputs_row.offset_transform_enabled = true
	_inputs_row.modulate = Color(1.0, 0.35, 0.35)
	var tween := create_tween()
	for offset_x: float in [-24.0, 21.0, -15.0, 9.0, 0.0]:
		tween.tween_property(_inputs_row, "offset_transform_position", Vector2(offset_x, 0.0), 0.05)
	tween.tween_property(_inputs_row, "modulate", Color.WHITE, 0.3)
