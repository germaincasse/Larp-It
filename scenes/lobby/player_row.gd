class_name PlayerRow
extends HBoxContainer
## Une ligne de joueur : pastille de couleur, emoji, pseudo, coche verte quand il est pret
## (lobby), haut-parleur quand il parle, mention, score ; dans le lobby, pour l'hote,
## boutons pour exclure ou bannir.
## Sert dans le lobby, les resultats et le classement final.

@onready var _swatch: ColorRect = %Swatch
@onready var _emoji: TextureRect = %Emoji
@onready var _name: Label = %Name
@onready var _ready_icon: TextureRect = %Ready
@onready var _speaking: TextureRect = %Speaking
@onready var _tag: Label = %Tag
@onready var _value: Label = %Value

var _player_id := 0
var _kick: Button
var _ban: Button

const _KICK_ICON := preload("res://assets/icons/lucide/log-out.svg")
const _BAN_ICON := preload("res://assets/icons/lucide/ban.svg")
## Secondes pour confirmer un ban (deuxieme clic) : il est garde d'une partie a l'autre.
const BAN_CONFIRM_TIME := 3.0


## (hote, lobby) boutons pour exclure ou bannir ce joueur.
func set_moderation(enabled: bool) -> void:
	if enabled and _kick == null:
		_kick = _icon_button(_KICK_ICON, "Kick")
		_kick.pressed.connect(func() -> void:
			Sfx.play("ui_click")
			Net.kick(_player_id))
		_ban = _icon_button(_BAN_ICON, "Ban")
		_ban.pressed.connect(_on_ban_pressed)
	if _kick != null:
		_kick.visible = enabled
		_ban.visible = enabled and not bool(Net.players.get(_player_id, {}).get("bot", false))


func _icon_button(icon: Texture2D, tooltip: String) -> Button:
	var button := Button.new()
	button.icon = icon
	# Icone a sa taille (24 px) : avec expand_icon, les marges du theme ne lui laissaient rien.
	button.expand_icon = false
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", 22)
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(40, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(button)
	return button


## Premier clic : "Ban?" ; deuxieme clic dans les BAN_CONFIRM_TIME secondes : banni.
func _on_ban_pressed() -> void:
	Sfx.play("ui_click")
	if _ban.text.is_empty():
		_ban.text = tr("Ban?")
		var target := _player_id
		get_tree().create_timer(BAN_CONFIRM_TIME).timeout.connect(func() -> void:
			if is_instance_valid(_ban) and _player_id == target:
				_ban.text = "")
		return
	_ban.text = ""
	Net.kick(_player_id, true)


## (lobby) coche verte a cote du nom, a la place de la mention "(ready)" (retour du test
## joueurs du 2026-12-06 : l'etat pret se lisait mal en texte).
func set_ready(is_ready: bool) -> void:
	_ready_icon.visible = is_ready


## `tag` : petite mention grisee apres le nom. `value` : texte aligne a droite (score...).
func set_player(player_id: int, tag: String = "", value: String = "") -> void:
	if player_id != _player_id and _ban != null:
		_ban.text = ""  # la ligne montre un autre joueur : plus de ban en attente
	_player_id = player_id
	_swatch.color = Net.player_color(player_id)
	PlayerPicture.put(_swatch, player_id)
	_emoji.texture = Emojis.texture(Net.player_emoji(player_id))
	_name.text = Net.player_name(player_id)
	_tag.text = tag
	_tag.visible = not tag.is_empty()
	_value.text = value
	_value.visible = not value.is_empty()
	visible = true


func _process(_delta: float) -> void:
	_speaking.visible = visible and Voice.is_speaking(_player_id)
