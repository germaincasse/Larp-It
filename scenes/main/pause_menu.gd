extends CanvasLayer
## Menu Echap pendant une session, maquette B-Pause : la barre du haut passe en "Menu open",
## un menu facon "demarrer" s'ouvre en haut a gauche (joueur, Back to the room, Settings,
## Leave the lobby, Quit the game). Quitter se confirme dans le menu meme, en rouge.
## Place avant Screen dans main.tscn : il recoit Echap apres les ecrans (console de hack,
## liberation de la souris), qui passent donc en premier.

const ROW_SCENE := preload("res://scenes/lobby/player_row.tscn")
const _ICONS := "res://assets/icons/lucide/%s.svg"

@onready var _settings_window: SettingsWindow = %SettingsWindow
@onready var _tutorial_window: TutorialWindow = %TutorialWindow
@onready var _root: Control = $Root

var _avatar: Panel
var _name: Label
var _role: Label
var _items := {}  ## "leave" / "quit" -> Button
var _confirm: PanelContainer
var _confirm_text: Label
var _confirm_button: Button
var _back: Button
var _asking := ""
var _players_panel: PanelContainer
var _player_list: VBoxContainer
var _shown_ids: Array = []  ## joueurs de la liste : refaite seulement s'ils changent (curseur en main)


func _ready() -> void:
	visible = false
	_root.theme = Office.theme()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_close())
	_root.add_child(dim)
	_root.move_child(dim, 0)

	var bar := OfficeBar.new("Larp Messenger")
	bar.set_chip_active(true)
	bar.set_detail(tr("Menu open"))
	_root.add_child(bar)

	var menu := Office.panel(Office.floating())
	menu.position = Vector2(12, 66)
	menu.custom_minimum_size.x = 510
	_root.add_child(menu)
	var column := Office.vbox(0)
	menu.add_child(column)

	var head_style := Office.box(Office.WHITE, 0, Office.RULE, 0, Vector2(24, 21))
	head_style.corner_radius_top_left = 16
	head_style.corner_radius_top_right = 16
	head_style.border_width_bottom = 2
	var head := Office.panel(head_style)
	column.add_child(head)
	var who := Office.hbox(18)
	head.add_child(who)
	_avatar = Office.dot(Office.GREEN, 60)
	who.add_child(_avatar)
	var texts := Office.vbox(0)
	_name = Office.label("", 24, 700)
	_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	texts.add_child(_name)
	_role = Office.label("", 18, 400, Office.MUTED)
	_role.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	texts.add_child(_role)
	who.add_child(texts)

	var list_pad := Office.margin(12, 12)
	column.add_child(list_pad)
	var list := Office.vbox(3)
	list_pad.add_child(list)
	_back = _item("Back to the room", Office.GREEN, "play", "Esc", _close)
	list.add_child(_back)
	list.add_child(_item("Settings", Office.SLATE, "settings", "", func() -> void:
		Sfx.play("ui_click")
		_ask("")
		_settings_window.open()))
	list.add_child(_item("How to play", Office.BLUE, "circle-help", "", func() -> void:
		_ask("")
		_tutorial_window.show_rules()))
	_items["leave"] = _item("Leave the lobby", Office.AMBER, "log-out", "", _ask.bind("leave"))
	list.add_child(_items["leave"])
	_items["quit"] = _item("Quit the game", Office.RED, "power", "", _ask.bind("quit"))
	_items["quit"].add_theme_color_override("font_color", Office.RED_TEXT)
	_items["quit"].add_theme_color_override("font_hover_color", Office.RED_TEXT)
	list.add_child(_items["quit"])

	# Confirmation dans le menu (rose) : Stay / Leave ou Quit.
	var confirm_pad := Office.margin(12, 0, 12, 12)
	column.add_child(confirm_pad)
	_confirm = Office.panel(Office.box(Office.RED_SOFT, 15, Office.RED_LINE, 2, Vector2(18, 18)))
	confirm_pad.add_child(_confirm)
	var confirm_column := Office.vbox(15)
	_confirm.add_child(confirm_column)
	_confirm_text = Office.label("", 21, 600)
	confirm_column.add_child(_confirm_text)
	var buttons := Office.hbox(12)
	confirm_column.add_child(buttons)
	var stay := Office.button("Stay")
	stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay.custom_minimum_size.y = 54
	stay.pressed.connect(_ask.bind(""))
	buttons.add_child(stay)
	_confirm_button = Office.button("", "Danger")
	_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_button.custom_minimum_size.y = 54
	_confirm_button.pressed.connect(_on_confirmed)
	buttons.add_child(_confirm_button)
	confirm_pad.visible = false
	_confirm.set_meta("pad", confirm_pad)

	_build_players()
	_root.move_child(_settings_window, -1)
	_root.move_child(_tutorial_window, -1)
	Net.players_changed.connect(func() -> void:
		if visible and _others() != _shown_ids:
			_fill_players())
	_settings_window.opened.connect(_tutorial_window.close)
	_tutorial_window.opened.connect(_settings_window.close)
	Net.session_ended.connect(func(_reason: String) -> void: _close())


## A droite du menu : le volume de chaque joueur, et de quoi exclure ou bannir pour l'hote.
func _build_players() -> void:
	_players_panel = Office.panel(Office.floating())
	_players_panel.position = Vector2(540, 66)
	_players_panel.custom_minimum_size.x = 720
	_root.add_child(_players_panel)
	var pad := Office.margin(24, 21)
	_players_panel.add_child(pad)
	var column := Office.vbox(12)
	pad.add_child(column)
	column.add_child(Office.label("Players", 24, 700))
	_player_list = Office.vbox(9)
	column.add_child(_player_list)


func _others() -> Array:
	return Net.player_ids().filter(func(id: int) -> bool: return id != Net.local_id())


func _fill_players() -> void:
	for row in _player_list.get_children():
		_player_list.remove_child(row)
		row.queue_free()
	_shown_ids = _others()
	_players_panel.visible = not _shown_ids.is_empty()
	for id: int in _shown_ids:
		var row := ROW_SCENE.instantiate() as PlayerRow
		_player_list.add_child(row)
		row.set_player(id)
		row.set_volume()
		row.set_moderation(Net.is_host())


## Ligne du menu : pastille d'icone, libelle, touche en option.
func _item(text: String, color: Color, glyph: String, key_text: String, on_pressed: Callable) -> Button:
	var button := Office.button(text, "Flat")
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 72
	button.add_theme_font_size_override("font_size", 22)
	button.icon = Office.square_icon(color, 33, load(_ICONS % glyph))
	Office.keep_icon_colors(button)
	button.add_theme_constant_override("h_separation", 18)
	if key_text != "":
		var key := Office.key(key_text, 16)
		key.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		key.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		key.grow_vertical = Control.GROW_DIRECTION_BOTH
		key.offset_right = -18
		button.add_child(key)
	button.pressed.connect(on_pressed)
	return button


## Ouvre la confirmation de `what` ("leave" ou "quit"), ou la ferme ("").
func _ask(what: String) -> void:
	Sfx.play("ui_click")
	_asking = what
	for key in _items:
		var style: StyleBoxFlat = Office.theme().get_stylebox(&"normal", &"Flat").duplicate()
		if key == what:
			style.bg_color = Office.RED_SOFT
		(_items[key] as Button).add_theme_stylebox_override("normal", style)
	(_confirm.get_meta("pad") as Control).visible = what != ""
	if what == "leave":
		_confirm_text.text = tr("Leave the lobby?")
		_confirm_button.text = tr("Leave")
	elif what == "quit":
		_confirm_text.text = tr("Quit the game?")
		_confirm_button.text = tr("Quit")


func _on_confirmed() -> void:
	Sfx.play("ui_click")
	var what := _asking
	_close()
	Net.leave()
	if what == "quit":
		get_tree().quit()


func _refresh_player() -> void:
	var id := Net.local_id()
	_name.text = Net.player_name(id)
	(_back.get_child(0) as Label).text = "B" if Gamepad.active else "Esc"
	_avatar.add_theme_stylebox_override("panel", Office.box(Net.player_color(id), 60))
	PlayerPicture.put(_avatar, id)
	_role.text = "%s · %s" % [tr("Host") if Net.is_host() else tr("Player"),
		tr("lobby with %d players") % Net.player_ids().size()]


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"toggle_mouse") or not (visible or Net.is_active()):
		return
	if visible:
		_close()
	else:
		_refresh_player()
		_fill_players()
		_ask("")
		visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Sfx.play("ui_click")
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# Le jeu a repris la souris (le joueur s'est remis a marcher) : le menu s'efface.
	if visible and Input.mouse_mode in [Input.MOUSE_MODE_CAPTURED, Input.MOUSE_MODE_CONFINED]:
		_close()


func _close() -> void:
	_settings_window.close()
	_tutorial_window.close()
	visible = false
