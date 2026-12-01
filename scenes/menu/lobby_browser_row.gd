class_name LobbyBrowserRow
extends PanelContainer
## Une ligne de la liste des salons publics (LobbyBrowser) : hote, joueurs, langue, region,
## ping, et bouton pour rejoindre.

signal join_pressed(lobby_id: int)

const FLAG_PATH := "res://assets/icons/flags/%s.svg"
## Ping (ms) en dessous duquel il s'affiche en vert, puis en jaune ; au-dela en rouge.
const PING_GOOD := 90
const PING_OK := 170
const _PING_COLORS: Array[Color] = [Color(0.3, 0.85, 0.45), Color(1, 0.78, 0.25), Color(1, 0.4, 0.4)]
const _GREY := Color(1, 1, 1, 0.45)

@onready var _host: Label = %Host
@onready var _players: Label = %Players
@onready var _flag: TextureRect = %Flag
@onready var _lang: Label = %Lang
@onready var _region: Label = %Region
@onready var _ping: Label = %Ping
@onready var _join: Button = %Join

var _lobby_id := 0


func _ready() -> void:
	_join.pressed.connect(func() -> void: join_pressed.emit(_lobby_id))


## `entry` : un salon de SteamService (voir SteamService._lobby_entry).
func show_lobby(entry: Dictionary) -> void:
	_lobby_id = int(entry.get("id", 0))
	# Le nom vient d'un inconnu : sans caracteres invisibles, et filtre comme les pseudos.
	var host := Game.clean_text(Net.clean_name(str(entry.get("host", ""))), Game.TextFilterScript.Context.NAME,
		int(entry.get("owner", 0)))
	_host.text = host if not host.is_empty() else "?"
	_players.text = "%d / %d" % [int(entry.get("players", 0)), int(entry.get("max", Net.MAX_PLAYERS))]
	var lang := str(entry.get("lang", ""))
	_flag.texture = load(FLAG_PATH % lang) if lang in Profile.LANGUAGES else null
	_lang.text = str(SettingsWindow.LANGUAGE_NAMES.get(lang, lang))
	var region := str(entry.get("region", ""))
	_region.text = region if not region.is_empty() else "-"
	var ping := int(entry.get("ping", -1))
	if ping < 0:
		_ping.text = "-"
		_ping.add_theme_color_override("font_color", _GREY)
	else:
		_ping.text = "%d ms" % ping
		_ping.add_theme_color_override("font_color", _PING_COLORS[0 if ping < PING_GOOD else (1 if ping < PING_OK else 2)])
