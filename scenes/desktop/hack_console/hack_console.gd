class_name HackConsole
extends PanelContainer
## Ecran du larpeur pendant la recherche : il n'a pas encore son PC, mais il voit en
## direct les ecrans des autres (une image par seconde environ) et peut les saboter.
## Il clique sur un ecran pour le choisir, puis sur un hack.
##
## Les ecrans sont deja dans la scene (noeud Screens, 7 tuiles) : on les remplit et on
## cache ceux en trop. Les boutons de hacks sont crees a partir du catalogue
## (res://data/hack_catalog.tres).

@export var hack_button_scene: PackedScene

var _target_id := 0
var _tiles: Dictionary = {}  ## id du joueur -> HackTargetTile

@onready var _countdown: Label = %Countdown
@onready var _screens: GridContainer = %Screens
@onready var _hacks: VBoxContainer = %Hacks
@onready var _empty_notice: Label = %EmptyNotice


func _ready() -> void:
	Game.screen_received.connect(_on_screen_received)
	Net.players_changed.connect(_fill_targets)
	for tile: HackTargetTile in _screens.get_children():
		tile.chosen.connect(_on_target_chosen)
	_fill_targets()
	_fill_hacks()


func _process(_delta: float) -> void:
	var wait := ceili(maxf(Game.time_left - Game.rules.larper_window, 0.0))
	_countdown.text = tr("PC in %d:%02d") % [wait / 60, wait % 60]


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
	if _target_id == 0 or Game.hack_cooldown_left(hack.id) > 0.0:
		return
	Game.request_hack(_target_id, hack.id)
	Sfx.play("hack_send")


func _on_screen_received(player_id: int, frame: Image) -> void:
	if _tiles.has(player_id):
		(_tiles[player_id] as HackTargetTile).show_frame(frame)
