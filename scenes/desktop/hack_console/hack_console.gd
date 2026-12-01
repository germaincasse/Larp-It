class_name HackConsole
extends PanelContainer
## Ecran du larpeur pendant la recherche : il n'a pas encore son PC, mais il voit en
## direct les ecrans des autres (une image par seconde environ) et peut les saboter.
## Il clique sur un ecran pour le choisir, puis sur un hack. Un double-clic ouvre
## l'ecran en grand, a cote des hacks (cet ecran est alors envoye plus vite).
##
## Les ecrans sont deja dans la scene (noeud Screens, 7 tuiles) : on les remplit et on
## cache ceux en trop. Les boutons de hacks sont crees a partir du catalogue
## (res://data/hack_catalog.tres).

@export var hack_button_scene: PackedScene

var _target_id := 0
var _tiles: Dictionary = {}  ## id du joueur -> HackTargetTile
var _focus_id := 0  ## joueur regarde en grand (0 : la grille de tous les ecrans)

@onready var _countdown: Label = %Countdown
@onready var _screens: GridContainer = %Screens
@onready var _hacks: VBoxContainer = %Hacks
@onready var _empty_notice: Label = %EmptyNotice
@onready var _focus: Control = %Focus
@onready var _focus_back: Control = %FocusBack
@onready var _focus_screen: TextureRect = %FocusScreen
@onready var _focus_name: Label = %FocusName


func _ready() -> void:
	Game.screen_received.connect(_on_screen_received)
	Net.players_changed.connect(_fill_targets)
	for tile: HackTargetTile in _screens.get_children():
		tile.chosen.connect(_on_target_chosen)
		tile.opened.connect(_open_focus)
	_focus_back.gui_input.connect(_on_focus_input)
	_fill_targets()
	_fill_hacks()


func _process(_delta: float) -> void:
	var wait := ceili(maxf(Game.time_left - Game.larper_pc_at, 0.0))
	_countdown.text = tr("PC in %d:%02d") % [wait / 60, wait % 60]
	_countdown.visible = Game.larper_pc_end < 0.0  # PC deja rendu puis repris : plus rien a attendre
	var busy := _target_id in Game.hacked_players
	for button in _hacks.get_children():
		(button as HackButton).target_busy = busy


func _fill_targets() -> void:
	var tiles := _screens.get_children()
	var others := Net.player_ids().filter(func(id: int) -> bool: return id != Net.local_id())
	_tiles.clear()
	for i in tiles.size():
		var tile := tiles[i] as HackTargetTile
		if i < others.size():
			tile.set_player(others[i])
			_tiles[others[i]] = tile
		else:
			tile.visible = false
	if not _tiles.has(_target_id):
		_target_id = others[0] if not others.is_empty() else 0
	_highlight_target()
	if _focus_id != 0 and not _tiles.has(_focus_id):
		_close_focus()


func _fill_hacks() -> void:
	for child in _hacks.get_children():
		child.queue_free()
	for hack in Game.catalog.hacks:
		if hack == null:
			continue
		var button := hack_button_scene.instantiate() as HackButton
		_hacks.add_child(button)
		button.set_hack(hack)
		button.hack_pressed.connect(_on_hack_pressed)
	_empty_notice.visible = Game.catalog.hacks.is_empty()


func _on_target_chosen(player_id: int) -> void:
	_target_id = player_id
	_highlight_target()
	Sfx.play("ui_click", -6.0)


func _highlight_target() -> void:
	for id: int in _tiles:
		(_tiles[id] as HackTargetTile).set_pressed_no_signal(id == _target_id)


func _on_hack_pressed(hack: HackDef) -> void:
	if _target_id == 0 or Game.hack_cooldown_left(hack.id) > 0.0 or _target_id in Game.hacked_players:
		return
	Game.request_hack(_target_id, hack.id)
	Sfx.play("hack_send")


func _on_screen_received(player_id: int, frame: Image) -> void:
	if _tiles.has(player_id):
		var tile := _tiles[player_id] as HackTargetTile
		tile.show_frame(frame)
		if player_id == _focus_id:
			_focus_screen.texture = tile.get_screen_texture()


# --- Ecran en grand ------------------------------------------------------------

func _open_focus(player_id: int) -> void:
	if not _tiles.has(player_id):
		return
	_focus_id = player_id
	_target_id = player_id
	_highlight_target.call_deferred()  # apres le double basculement du bouton
	_screens.visible = false
	_focus.visible = true
	_focus_screen.texture = (_tiles[player_id] as HackTargetTile).get_screen_texture()
	_focus_name.text = Net.player_name(player_id)
	_focus_name.add_theme_color_override("font_color", Net.player_color(player_id))
	Game.watch_screen(player_id)
	Sfx.play("ui_click", -6.0)


func _close_focus() -> void:
	if _focus_id == 0:
		return
	_focus_id = 0
	_focus.visible = false
	_screens.visible = true
	Game.watch_screen(0)


func _on_focus_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and (mouse.double_click or mouse.button_index == MOUSE_BUTTON_RIGHT):
		_close_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _focus_id != 0 and is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		_close_focus()
		get_viewport().set_input_as_handled()
