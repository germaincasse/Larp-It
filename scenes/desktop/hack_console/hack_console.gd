class_name HackConsole
extends PanelContainer
## Ecran du larpeur pendant la recherche : il n'a pas encore son PC, mais il voit en
## direct les ecrans des autres et prepare ses sabotages. Un clic sur un hack le copie sur sa
## cle USB ; le hack part quand il branche la cle sur le routeur de sa cible, dans la salle des
## serveurs (cdi_phase.gd). Un clic sur un ecran le met en avant, un double-clic l'ouvre en
## grand, a cote des hacks (la place de ses fenetres arrive alors plus souvent).
##
## Aucune image d'ecran ne voyage : chaque ecran est reconstruit ici (ScreenMirror) a partir
## de petits messages (Game.screen_layouts, Game.screen_pages). L'ecran d'un bot est invente
## sur place (BotScreenSim). Un joueur qui subit un hack montre l'icone et le nom du hack ;
## en grand, il envoie en plus de petites images de son ecran (le hack, sa souris).
##
## Les tuiles sont deja dans la scene (noeud Screens, 7 tuiles) : on les remplit et on
## cache celles en trop. Leurs ecrans ne sont crees que lorsque la console s'affiche.
## Les boutons de hacks sont crees a partir du catalogue (res://data/hack_catalog.tres).

@export var hack_button_scene: PackedScene
## Secondes au moins pendant lesquelles un ecran montre le hack qu'on vient d'envoyer, meme
## si la victime s'en debarrasse aussitot (ou si l'hote n'a pas encore confirme).
@export var hack_overlay_min_time: float = 3.0

var _target_id := 0
var _tiles: Dictionary = {}  ## id du joueur -> HackTargetTile
var _focus_id := 0  ## joueur regarde en grand (0 : la grille de tous les ecrans)
## id du joueur -> { "def": HackDef, "until": instant (ms) } du dernier hack envoye.
var _sent_hacks: Dictionary = {}
## id du joueur -> vrai s'il est assis a son PC (Game.player_moved). Absent : assis.
var _seated: Dictionary = {}
## Ce que porte la cle USB, au-dessus des hacks.
var _usb_label := Label.new()

@onready var _countdown: Label = %Countdown
@onready var _screens: GridContainer = %Screens
@onready var _hacks: VBoxContainer = %Hacks
@onready var _empty_notice: Label = %EmptyNotice
@onready var _focus: Control = %Focus
@onready var _focus_back: Control = %FocusBack
@onready var _focus_holder: Control = %FocusHolder
@onready var _focus_name: Label = %FocusName


func _ready() -> void:
	Game.screen_layout_received.connect(_on_layout_received)
	Game.screen_page_received.connect(_on_page_received)
	Game.hack_frame_received.connect(_on_hack_frame)
	Game.player_moved.connect(_on_player_moved)
	Net.players_changed.connect(_fill_targets)
	visibility_changed.connect(_build_mirrors)
	for tile: HackTargetTile in _screens.get_children():
		tile.chosen.connect(_on_target_chosen)
		tile.opened.connect(_open_focus)
	_focus_back.gui_input.connect(_on_focus_input)
	Game.hack_sent.connect(func(target_id: int, hack_id: StringName) -> void:
		_sent_hacks[target_id] = {"def": Game.catalog.find(hack_id),
			"until": Time.get_ticks_msec() + int(hack_overlay_min_time * 1000.0)})
	Game.usb_changed.connect(_refresh_usb)
	_usb_label.theme_type_variation = &"TermLabel"
	_usb_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_usb_label.custom_minimum_size.x = 300.0
	_hacks.add_sibling(_usb_label)
	_hacks.get_parent().move_child(_usb_label, _hacks.get_index())
	_refresh_usb()
	_fill_targets()
	_fill_hacks()


func _process(_delta: float) -> void:
	var wait := ceili(maxf(Game.time_left - Game.larper_pc_at, 0.0))
	_countdown.text = tr("PC in %d:%02d") % [wait / 60, wait % 60]
	# PC deja rendu puis repris, ou jamais rendu (larper_window a 0) : plus rien a attendre.
	_countdown.visible = Game.larper_pc_end < 0.0 and Game.rules.larper_window > 0.0
	_refresh_hack_overlays()


func _refresh_usb() -> void:
	var hack := Game.catalog.find(Game.usb_hack)
	if hack == null:
		_usb_label.text = tr("Click a hack to copy it to your USB stick.")
	else:
		_usb_label.text = tr("On your USB stick: %s. Plug it into your target's router in the server room.") \
				% tr(hack.display_name)


func _fill_targets() -> void:
	var tiles := _screens.get_children()
	var others := Net.player_ids().filter(func(id: int) -> bool: return id != Net.local_id())
	_tiles.clear()
	for i in tiles.size():
		var tile := tiles[i] as HackTargetTile
		if i < others.size():
			tile.set_player(others[i])
			tile.set_standing(not _is_seated(others[i]))
			_tiles[others[i]] = tile
		else:
			tile.visible = false
	if not _tiles.has(_target_id):
		_target_id = others[0] if not others.is_empty() else 0
	_highlight_target()
	if _focus_id != 0 and not _tiles.has(_focus_id):
		_close_focus()
	_build_mirrors()
	# Le joueur regarde en grand a pu changer de tuile (un autre est parti) : son ecran tout
	# neuf rejoint la vue en grand.
	var focused := _tiles.get(_focus_id) as HackTargetTile
	if focused != null and focused.mirror != null and focused.mirror.get_parent() != _focus_holder:
		focused.mirror.reparent(_focus_holder, false)


## Cree les ecrans reconstruits des joueurs, seulement quand la console est a l'ecran
## (donc chez le larpeur) : un expert n'en charge jamais aucun.
func _build_mirrors() -> void:
	if not is_visible_in_tree():
		return
	for id: int in _tiles:
		if (_tiles[id] as HackTargetTile).ensure_mirror():
			_on_layout_received(id)
			_on_page_received(id)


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
	if Game.hack_cooldown_left(hack.id) > 0.0:
		return
	Game.load_usb(hack.id)
	Sfx.play("ui_click")


func _is_seated(player_id: int) -> bool:
	return bool(_seated.get(player_id, true))


## Un joueur leve de son PC peut subir les hacks HackDef.requires_standing : sa tuile le montre.
func _on_player_moved(player_id: int, _position: Vector3, _yaw: float, _pitch: float, seated: bool) -> void:
	if _is_seated(player_id) == seated:
		return
	_seated[player_id] = seated
	var tile := _tiles.get(player_id) as HackTargetTile
	if tile != null:
		tile.set_standing(not seated)


## L'ecran d'un joueur montre le hack qu'on lui a envoye tant que l'hote le dit hacke.
func _refresh_hack_overlays() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _tiles:
		var mirror := (_tiles[id] as HackTargetTile).mirror
		if mirror == null:
			continue
		var sent: Dictionary = _sent_hacks.get(id, {})
		if not sent.is_empty() and (id in Game.hacked_players or now < int(sent["until"])):
			mirror.show_hack(sent["def"])
		else:
			mirror.clear_hack()


## Un bot n'envoie rien : s'il arrivait quelque chose a son nom, on garde l'ecran invente.
func _real_mirror(player_id: int) -> ScreenMirror:
	var tile := _tiles.get(player_id) as HackTargetTile
	return tile.mirror if tile != null and not tile.is_bot() else null


func _on_layout_received(player_id: int) -> void:
	var mirror := _real_mirror(player_id)
	if mirror != null and Game.screen_layouts.has(player_id):
		mirror.apply_layout(Game.screen_layouts[player_id])


func _on_page_received(player_id: int) -> void:
	var mirror := _real_mirror(player_id)
	if mirror != null and Game.screen_pages.has(player_id):
		mirror.apply_page(Game.screen_pages[player_id])


## Vue en grand d'un joueur hacke : on voit le hack et ce qu'il en fait, pas seulement son nom.
func _on_hack_frame(player_id: int, jpg: PackedByteArray, cursor: Vector2) -> void:
	var mirror := _real_mirror(player_id)
	if mirror != null and player_id == _focus_id and player_id in Game.hacked_players:
		mirror.show_frame(jpg, cursor)


# --- Ecran en grand ------------------------------------------------------------

## L'ecran du joueur quitte sa tuile (cachee avec la grille) pour la vue en grand.
func _open_focus(player_id: int) -> void:
	if not _tiles.has(player_id):
		return
	if _focus_id != 0:
		_close_focus()
	var tile := _tiles[player_id] as HackTargetTile
	_focus_id = player_id
	_target_id = player_id
	_highlight_target.call_deferred()  # apres le double basculement du bouton
	_screens.visible = false
	_focus.visible = true
	if tile.mirror != null:
		tile.mirror.reparent(_focus_holder, false)
	_focus_name.text = Net.player_name(player_id)
	_focus_name.add_theme_color_override("font_color", Net.player_color(player_id))
	Game.watch_screen(player_id)
	Sfx.play("ui_click", -6.0)


func _close_focus() -> void:
	if _focus_id == 0:
		return
	if _tiles.has(_focus_id):
		(_tiles[_focus_id] as HackTargetTile).take_back_mirror()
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
