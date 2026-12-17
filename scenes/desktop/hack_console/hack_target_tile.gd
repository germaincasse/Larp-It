class_name HackTargetTile
extends Button
## L'ecran d'un joueur, vu en direct par le larpeur : un ScreenMirror reduit a la taille
## de la tuile, reconstruit a partir de ce qui arrive du reseau (ou invente pour un bot).
## Cliquer sur l'ecran le met en avant, double-cliquer l'ouvre en grand. Sert aussi de fenetre
## (debout devant un routeur) sur l'ecran du joueur de ce routeur, voir cdi_phase.gd.

signal chosen(player_id: int)
signal opened(player_id: int)

## Ecran reconstruit. Instancie seulement chez le larpeur, quand la console s'affiche
## (ensure_mirror) : les autres joueurs n'en chargent aucun.
@export var mirror_scene: PackedScene

var player_id := 0
## L'ecran de ce joueur, ou null tant que la console n'a pas ete affichee.
var mirror: ScreenMirror

var _bot_sim: BotScreenSim

@onready var _holder: Control = %MirrorHolder
@onready var _name: Label = %Name
@onready var _away: Control = %Away


func _ready() -> void:
	toggled.connect(func(pressed: bool) -> void:
		if pressed:
			chosen.emit(player_id))


func _gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.double_click and mouse.button_index == MOUSE_BUTTON_LEFT:
		opened.emit(player_id)


func set_player(id: int) -> void:
	if id != player_id:
		_drop_mirror()  # l'ecran d'un autre joueur ne doit rien garder du precedent
	player_id = id
	_name.text = Net.player_name(id)
	_name.add_theme_color_override("font_color", Net.player_color(id))
	visible = true


## Le joueur s'est leve de son PC (empreintes a cote de son nom) : les hacks
## HackDef.requires_standing deviennent possibles sur lui.
func set_standing(standing: bool) -> void:
	_away.visible = standing


## Cree l'ecran reconstruit s'il n'existe pas encore. Renvoie vrai s'il vient d'etre cree
## (la console lui donne alors ce qu'elle sait deja du joueur).
func ensure_mirror() -> bool:
	if mirror != null or mirror_scene == null or player_id == 0:
		return false
	mirror = mirror_scene.instantiate() as ScreenMirror
	_holder.add_child(mirror)
	mirror.set_cursor_color(Net.player_color(player_id))
	if is_bot():
		_bot_sim = BotScreenSim.new()
		_bot_sim.mirror = mirror
		add_child(_bot_sim)
	return true


## Un bot n'envoie pas son ecran : le larpeur l'invente (BotScreenSim).
func is_bot() -> bool:
	return bool((Net.players.get(player_id, {}) as Dictionary).get("bot", false))


## Rapatrie l'ecran dans la tuile apres la vue en grand.
func take_back_mirror() -> void:
	if mirror != null and mirror.get_parent() != _holder:
		mirror.reparent(_holder, false)


func _drop_mirror() -> void:
	if _bot_sim != null:
		_bot_sim.queue_free()
		_bot_sim = null
	if mirror != null:
		mirror.queue_free()
		mirror = null
