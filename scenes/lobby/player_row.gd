class_name PlayerRow
extends HBoxContainer
## Une ligne de joueur : pastille de couleur, emoji, pseudo, mention, score.
## Sert dans le lobby, les resultats et le classement final.

@onready var _swatch: ColorRect = %Swatch
@onready var _emoji: TextureRect = %Emoji
@onready var _name: Label = %Name
@onready var _tag: Label = %Tag
@onready var _value: Label = %Value


## `tag` : petite mention grisee apres le nom. `value` : texte aligne a droite (score...).
func set_player(player_id: int, tag: String = "", value: String = "") -> void:
	_swatch.color = Net.player_color(player_id)
	_emoji.texture = Emojis.texture(Net.player_emoji(player_id))
	_name.text = Net.player_name(player_id)
	_tag.text = tag
	_tag.visible = not tag.is_empty()
	_value.text = value
	_value.visible = not value.is_empty()
	visible = true
