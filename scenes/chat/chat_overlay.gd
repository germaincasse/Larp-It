extends CanvasLayer
## Chat textuel des ecrans sans colonne de chat (lobby et vote), en bas a gauche : les
## messages des joueurs (TextChat.message_received), le champ de saisie (ChatInput), le rappel
## de la touche pour ecrire, et la pastille du micro coupe. Instancie par l'autoload TextChat :
## au-dessus de toutes les scenes du jeu, sans toucher a celles du lobby ou du vote.
## Pendant les exposes, la colonne de chat du direct (StreamOverlay) prend le relais.

## Ecrans ou cette colonne s'affiche (TextChat.PHASES, sauf les exposes).
const SHOWN_PHASES: Array[Game.Phase] = [Game.Phase.LOBBY, Game.Phase.VOTE]

## Scene d'une ligne de chat (res://scenes/talk/chat_message.tscn).
@export var message_scene: PackedScene
## Nombre de messages gardes ; les plus anciens sont retires.
@export var max_messages: int = 30

@onready var _root: Control = $Root
@onready var _panel: Control = %ChatPanel
@onready var _messages: VBoxContainer = %ChatMessages
@onready var _input: ChatInput = %ChatInput
@onready var _hint: Control = %ChatHint
@onready var _hint_key: Label = %ChatHintKey
@onready var _column: Control = $Root/Column
@onready var _mic_off: MicOffBadge = $Root/Column/MicOff
## Lobby : ligne sous le bouton Customise (LobbyUI, bas a 93 px du bord) pour les pastilles.
var _lobby_row := HBoxContainer.new()


func _ready() -> void:
	_lobby_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_row.add_theme_constant_override("separation", 10)
	_lobby_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_lobby_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lobby_row.offset_left = 24.0
	_lobby_row.offset_top = -24.0
	_lobby_row.offset_bottom = -24.0
	_root.add_child(_lobby_row)
	TextChat.message_received.connect(_on_message)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh())
	Net.session_started.connect(_refresh)
	Net.session_ended.connect(func(_reason: String) -> void:
		_clear()
		_refresh())
	Profile.bindings_changed.connect(_refresh_keys)
	_input.closed.connect(_refresh)
	_clear()  # les lignes d'exemple de la scene (editeur)
	_refresh_keys()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not _root.visible or _input.is_open() or not TextChat.is_available():
		return
	if event.is_action_pressed(TextChat.OPEN_ACTION) and not event.is_echo():
		get_viewport().set_input_as_handled()
		# Le champ est dans le panneau, cache tant qu'il n'y a pas de message (lobby) : visible
		# d'abord, sinon il ne prend pas le clavier et le chat ne sert a rien (playtest 2026-12).
		_panel.visible = true
		_input.open()
		_refresh()


func _refresh() -> void:
	_root.visible = Net.is_active() and Game.phase in SHOWN_PHASES
	if not _root.visible:
		_input.close()
	# Vide et sans saisie : seulement le rappel de la touche (une colonne vide ne sert a rien).
	_panel.visible = _input.is_open() or _messages.get_child_count() > 0
	# Lobby : le bouton Customise tient le coin en bas a gauche ; les messages passent au-dessus,
	# les pastilles (chat, micro coupe) en ligne juste en dessous.
	var lobby := Game.phase == Game.Phase.LOBBY
	_hint.visible = not _input.is_open()
	_column.offset_left = 20.0
	_column.offset_bottom = -170.0 if lobby else -30.0
	_column.offset_right = _column.offset_left + 256.0
	for badge: Control in [_hint, _mic_off]:
		if badge.get_parent() != (_lobby_row if lobby else _column):
			badge.reparent(_lobby_row if lobby else _column, false)


func _refresh_keys() -> void:
	_hint_key.text = TextChat.key_label(TextChat.OPEN_ACTION)


func _on_message(player_id: int, text: String) -> void:
	if message_scene == null:
		return
	var line := message_scene.instantiate() as ChatMessage
	_messages.add_child(line)
	line.setup(Net.player_name(player_id), text, Net.player_color(player_id))
	while _messages.get_child_count() > max_messages:
		var oldest := _messages.get_child(0)
		_messages.remove_child(oldest)
		oldest.queue_free()
	_refresh()


func _clear() -> void:
	for line in _messages.get_children():
		_messages.remove_child(line)
		line.queue_free()
