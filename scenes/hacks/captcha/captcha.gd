extends HackEffect
## Hack "Captcha" : un faux "prouvez que vous n'etes pas un robot" bloque tout l'ecran.
## La victime doit cocher, dans une grille de 9 images, toutes celles qui correspondent
## a une consigne absurde ("Select all Big Dippers" : ce sont les louches ; en francais
## "Sélectionne les trucs louches"). Il faut reussir
## `grids_to_win` grilles d'affilee ; une erreur remet le compteur a zero.
##
## Pour ajouter une image : un element dans `tiles` (image + etiquettes).
## Pour ajouter une consigne : une ligne dans `prompts` (texte affiche -> etiquette).
## Une consigne tient en une ligne courte : Germain veut tres peu de texte a l'ecran.
## Une etiquette qui commence par "!" veut dire "tout ce qui n'a PAS cette etiquette".

const CaptchaCell := preload("res://scenes/hacks/captcha/captcha_cell.gd")

## Images possibles de la grille.
@export var tiles: Array[HackCaptchaTile] = []
## Consignes : texte affiche en gros -> etiquette des bonnes cases.
@export var prompts: Dictionary[String, String] = {}
## Nombre de grilles a reussir d'affilee.
@export var grids_to_win: int = 2
## Nombre de bonnes cases par grille (au hasard entre les deux).
@export var min_correct: int = 2
@export var max_correct: int = 4
## Delai (secondes) avant la fermeture une fois le captcha reussi.
@export var success_delay: float = 1.0

var _streak := 0
var _prompt := ""
var _answer: Array[bool] = []
var _locked := false

@onready var _cells: Array[Node] = %Grid.get_children()
@onready var _prompt_label: Label = %PromptLabel
@onready var _progress_label: Label = %ProgressLabel
@onready var _verify_button: Button = %VerifyButton
@onready var _reload_button: Button = %ReloadButton
@onready var _panel: Control = %CaptchaPanel
@onready var _header: Control = %Header


func _start() -> void:
	_verify_button.pressed.connect(_verify)
	_reload_button.pressed.connect(func() -> void:
		_streak = 0
		_new_grid())
	_new_grid()


## Tire une consigne et remplit la grille.
func _new_grid() -> void:
	var keys := prompts.keys()
	if keys.size() > 1:
		keys.erase(_prompt)
	_prompt = str(keys[rng.randi() % keys.size()]) if not keys.is_empty() else ""
	var tag := str(prompts.get(_prompt, ""))
	var inverted := tag.begins_with("!")
	tag = tag.trim_prefix("!")
	var matching: Array[HackCaptchaTile] = []
	var others: Array[HackCaptchaTile] = []
	for tile in tiles:
		if tile == null:
			continue
		if tile.tags.has(tag) != inverted:
			matching.append(tile)
		else:
			others.append(tile)
	var correct := rng.randi_range(min_correct, max_correct)
	if inverted:
		correct = _cells.size() - correct
	if matching.is_empty():
		correct = 0
	if others.is_empty():
		correct = _cells.size()
	_shuffle(matching)
	_shuffle(others)
	# On remplit les bonnes cases puis les autres, en reutilisant les images s'il en
	# manque (trois fois le meme pate, c'est encore plus credible).
	var picks: Array[Dictionary] = []
	for i in _cells.size():
		if i < correct:
			picks.append({"tile": matching[i % matching.size()], "good": true})
		else:
			picks.append({"tile": others[(i - correct) % others.size()], "good": false})
	_shuffle(picks)
	_answer.clear()
	for i in _cells.size():
		var cell := _cells[i] as CaptchaCell
		cell.show_tile((picks[i]["tile"] as HackCaptchaTile).texture)
		_answer.append(bool(picks[i]["good"]))
	_prompt_label.text = tr(_prompt)
	_refresh_progress()


func _verify() -> void:
	if _locked:
		return
	var ok := true
	for i in _cells.size():
		if (_cells[i] as CaptchaCell).button_pressed != _answer[i]:
			ok = false
			break
	if not ok:
		_streak = 0
		Sfx.play("captcha_fail")
		_shake_panel()
		_flash_header(Color(1.0, 0.35, 0.35))
		_new_grid()
		return
	_streak += 1
	Sfx.play("captcha_ok")
	if _streak >= grids_to_win:
		_locked = true
		_prompt_label.text = tr("Not a robot!")
		_flash_header(Color(0.4, 1.0, 0.4))
		_refresh_progress()
		var tween := create_tween()
		tween.tween_interval(success_delay)
		tween.tween_callback(finish)
		return
	_flash_header(Color(0.4, 1.0, 0.4))
	_new_grid()


func _refresh_progress() -> void:
	_progress_label.text = "%d / %d" % [mini(_streak + 1, grids_to_win), grids_to_win]


func _shake_panel() -> void:
	_panel.offset_transform_enabled = true
	var tween := create_tween()
	for offset_x: float in [-27.0, 24.0, -18.0, 12.0, 0.0]:
		tween.tween_property(_panel, "offset_transform_position", Vector2(offset_x, 0.0), 0.05)


## Melange avec le generateur du hack (le meme hack donne la meme sequence partout).
func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = list[i]
		list[i] = list[j]
		list[j] = swap


## Le bandeau de consigne vire au rouge (erreur) ou au vert (reussite) un instant :
## le joueur comprend sans avoir a lire de phrase.
func _flash_header(color: Color) -> void:
	_header.modulate = color
	create_tween().tween_property(_header, "modulate", Color.WHITE, 0.5)
