class_name LobbyBrowser
extends OsWindow
## Liste des salons publics ("Trouver une partie") : hote, joueurs, langue, region et ping de
## chaque salon, filtre par langues (plusieurs a la fois, garde dans le profil), actualiser,
## rejoindre, et partie rapide (le salon le plus proche du filtre, ou un nouveau salon public).
## La langue n'est plus demandee a chaque fois : c'est un reglage de l'hote (lobby).

const ROW_SCENE := preload("res://scenes/menu/lobby_browser_row.tscn")
const FLAG_PATH := "res://assets/icons/flags/%s.svg"

@onready var _all: Button = %AllLanguages
@onready var _filters: HFlowContainer = %LangFilters
@onready var _rows: VBoxContainer = %LobbyRows
@onready var _empty: Label = %EmptyLabel
@onready var _refresh: Button = %RefreshButton
@onready var _quick: Button = %QuickMatchButton

## Code de langue -> son bouton de filtre.
var _lang_buttons: Dictionary = {}


func _ready() -> void:
	super()
	# Un bouton par langue, sur le modele du bouton "Toutes" (avant de brancher ses signaux).
	for code in Profile.LANGUAGES:
		var button := _all.duplicate() as Button
		button.text = ""
		button.icon = load(FLAG_PATH % code)
		button.tooltip_text = str(SettingsWindow.LANGUAGE_NAMES.get(code, code))
		button.custom_minimum_size.x = 64
		button.toggled.connect(_on_lang_toggled.unbind(1))
		_filters.add_child(button)
		_lang_buttons[code] = button
	_all.pressed.connect(_on_all_pressed)
	_refresh.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		refresh())
	_quick.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		close()
		Net.find_match())  # le menu affiche "Connecting..." pendant la recherche
	SteamService.lobby_list_received.connect(show_lobbies)
	opened.connect(refresh)
	_show_filter()


## Redemande la liste a Steam (la reponse arrive par show_lobbies).
func refresh() -> void:
	_refresh.disabled = true
	_empty.text = tr("Searching...")
	_empty.show()
	for row in _rows.get_children():
		row.queue_free()
	SteamService.request_lobby_list(Profile.lobby_filter)


## Affiche `lobbies` (voir SteamService._lobby_entry). Public pour les tests et les captures.
func show_lobbies(lobbies: Array[Dictionary]) -> void:
	_refresh.disabled = false
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for entry in lobbies:
		var row := ROW_SCENE.instantiate() as LobbyBrowserRow
		_rows.add_child(row)
		row.show_lobby(entry)
		row.join_pressed.connect(_join)
	_empty.text = tr("No lobbies found")
	_empty.visible = lobbies.is_empty()


func _join(lobby_id: int) -> void:
	Sfx.play("ui_click")
	close()
	Net.join_steam(lobby_id)


## "Toutes" : retire le filtre de langue.
func _on_all_pressed() -> void:
	Sfx.play("ui_click")
	Profile.set_lobby_filter([])
	_show_filter()
	refresh()


func _on_lang_toggled() -> void:
	Sfx.play("ui_click")
	var codes: PackedStringArray = []
	for code: String in _lang_buttons:
		if (_lang_buttons[code] as Button).button_pressed:
			codes.append(code)
	Profile.set_lobby_filter(codes)
	_show_filter()
	refresh()


func _show_filter() -> void:
	_all.set_pressed_no_signal(Profile.lobby_filter.is_empty())
	for code: String in _lang_buttons:
		(_lang_buttons[code] as Button).set_pressed_no_signal(code in Profile.lobby_filter)
