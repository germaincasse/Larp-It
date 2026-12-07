class_name GameSettingsWindow
extends OsWindow
## Reglages de partie de l'hote, ouverts depuis le lobby : Expert Mode, notes sur le
## telephone, filtre de gros mots, salon public, duree des phases, recharge des hacks,
## themes et sujets tires au sort, bans. Chaque changement est applique et enregistre
## tout de suite (Game.set_rule, set_hack_cooldown, set_topic_enabled...) : pas de bouton
## de validation.
## Une seule page qui defile, sans onglets (retour du test joueurs du 2026-12-06 : plus
## simple a lire) ; les listes longues (recharges par hack, themes) sont des
## FoldableContainer replies par defaut. Les explications sont en infobulles.
## Les curseurs ont `scrollable` a false (seconds_row.tscn) : la molette fait defiler la
## page au lieu de changer une duree au passage.

const SecondsRow := preload("res://scenes/lobby/seconds_row.gd")
const SECONDS_ROW_SCENE := preload("res://scenes/lobby/seconds_row.tscn")

@onready var _expert_mode: CheckBox = %ExpertMode
@onready var _phone_notes: CheckBox = %PhoneNotes
@onready var _profanity_filter: CheckBox = %ProfanityFilter
@onready var _public_lobby: CheckBox = %PublicLobby
@onready var _timer_list: VBoxContainer = %List
@onready var _global_cooldown: SecondsRow = $VBox/Content/Box/Scroll/Rows/Hacks/List/GlobalCooldown
@onready var _hack_rows: VBoxContainer = %HackRows
@onready var _tree: Tree = %ThemeTree
@onready var _clear_bans: Button = %ClearBansButton
@onready var _reset: Button = %ResetButton

## id du hack -> sa ligne (ajoutees une fois, depuis Game.catalog).
var _hack_row_by_id: Dictionary = {}


func _ready() -> void:
	super()
	for row: SecondsRow in _timer_rows():
		var rule := row.rule
		row.seconds_changed.connect(func(value: float) -> void: Game.set_rule(rule, value))
	for hack in Game.catalog.hacks:
		if hack == null:
			continue
		var row := SECONDS_ROW_SCENE.instantiate() as SecondsRow
		row.text = hack.display_name
		var hack_id := hack.id
		row.seconds_changed.connect(func(value: float) -> void: Game.set_hack_cooldown(hack_id, value))
		_hack_rows.add_child(row)
		_hack_row_by_id[hack.id] = row

	_expert_mode.toggled.connect(func(on: bool) -> void: Game.set_player_topics(not on))
	_phone_notes.toggled.connect(func(on: bool) -> void: Game.set_phone_notes(on))
	_profanity_filter.toggled.connect(func(on: bool) -> void: Game.set_profanity_filter(on))
	# Un salon public est ouvert a des inconnus : le filtre s'active avec (decochable ensuite).
	_public_lobby.toggled.connect(func(on: bool) -> void:
		Game.set_lobby_public(on)
		if on and not _profanity_filter.button_pressed:
			_profanity_filter.set_pressed_no_signal(true)
			Game.set_profanity_filter(true, false))
	_clear_bans.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Net.clear_bans()
		_fill_bans())
	_reset.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Game.reset_settings()
		_fill())

	# Meme allure que les listes du theme (ItemList) : le theme ne style pas Tree.
	for style in ["panel", "focus", "selected", "selected_focus"]:
		_tree.add_theme_stylebox_override(style, get_theme_stylebox(style.trim_suffix("_focus"), "ItemList"))
	for color in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		_tree.add_theme_color_override(color, get_theme_color(color, "ItemList"))
	_tree.item_edited.connect(func() -> void:
		var item := _tree.get_edited()
		Game.set_topic_enabled(str(item.get_metadata(0)), item.is_checked(0)))


func open() -> void:
	_fill()
	super()


## Relit tous les reglages depuis Game (themes de la langue du moment compris).
func _fill() -> void:
	_expert_mode.set_pressed_no_signal(not Game.rules.player_topics)
	_phone_notes.set_pressed_no_signal(Game.rules.phone_notes)
	_profanity_filter.set_pressed_no_signal(Game.rules.profanity_filter)
	_public_lobby.set_pressed_no_signal(SteamService.lobby_public)
	_public_lobby.disabled = Net.transport != Net.Transport.STEAM

	for row: SecondsRow in _timer_rows():
		row.set_seconds(float(Game.rules.get(row.rule)), Game.rule_minimum(row.rule))
	for hack in Game.catalog.hacks:
		if hack != null and _hack_row_by_id.has(hack.id):
			(_hack_row_by_id[hack.id] as SecondsRow).set_seconds(hack.cooldown, 0.0)

	_fill_topics()
	_fill_bans()


func _fill_topics() -> void:
	_tree.clear()
	var root := _tree.create_item()
	for entry: Dictionary in Game.topic_entries():
		var theme_id := str(entry.get("id", ""))
		var theme_item := _tree.create_item(root)
		_check_item(theme_item, str(entry.get("name", theme_id)), Game.topic_key(theme_id))
		theme_item.collapsed = true
		for subject: Dictionary in entry.get("subjects", []):
			_check_item(_tree.create_item(theme_item), str(subject["name"]), Game.topic_key(theme_id, str(subject["name"])))


func _fill_bans() -> void:
	_clear_bans.text = tr("Clear bans (%d)") % Net.ban_count()
	_clear_bans.disabled = Net.ban_count() == 0


## Durees de GameRules posees dans la scene (dont la recharge commune des hacks).
func _timer_rows() -> Array[SecondsRow]:
	var rows: Array[SecondsRow] = [_global_cooldown]
	for child in _timer_list.get_children():
		if child is SecondsRow:
			rows.append(child as SecondsRow)
	return rows


func _check_item(item: TreeItem, text: String, key: String) -> void:
	item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
	item.set_editable(0, true)
	# noms deja dans la langue des sujets : pas de traduction de l'interface
	item.set_auto_translate_mode(0, Node.AUTO_TRANSLATE_MODE_DISABLED)
	item.set_text(0, text)
	item.set_checked(0, Game.is_topic_enabled(key))
	item.set_metadata(0, key)
