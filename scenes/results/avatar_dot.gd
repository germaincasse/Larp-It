@tool
class_name AvatarDot
extends Control
## Visage d'un joueur pour l'interface : son emoji sur un disque de sa couleur, comme la tete
## de son avatar. Petite marque optionnelle en bas a droite (juste, faux, inconnu) pour les
## accusations. Taille libre : tout est en ancres, le meme noeud sert de pastille et de
## grand portrait.

enum Mark { NONE, RIGHT, WRONG, UNKNOWN }

const MARK_ICONS := {
	Mark.RIGHT: preload("res://assets/icons/lucide/check.svg"),
	Mark.WRONG: preload("res://assets/icons/lucide/x.svg"),
	Mark.UNKNOWN: preload("res://assets/icons/lucide/circle-question-mark.svg"),
}
const MARK_COLORS := {
	Mark.RIGHT: Color(0.2, 0.74, 0.38),
	Mark.WRONG: Color(0.88, 0.25, 0.27),
	Mark.UNKNOWN: Color(0.4, 0.4, 0.48),
}

## Couleur du disque, reglable dans l'editeur pour voir la scene comme en jeu.
@export var disc_color: Color = Color(1, 0.3, 0.3):
	set(value):
		disc_color = value
		if is_node_ready():
			_disc.color = value

@onready var _disc: ColorRect = $Disc
@onready var _emoji: TextureRect = $Emoji
@onready var _mark: Control = $Mark
@onready var _mark_icon: TextureRect = $Mark/Icon
@onready var _mark_disc: ColorRect = $Mark/Disc


func _ready() -> void:
	_disc.color = disc_color


func set_player(player_id: int) -> void:
	disc_color = Net.player_color(player_id)
	_emoji.texture = Emojis.texture(Net.player_emoji(player_id))
	_emoji.visible = true


## Joueur encore inconnu (roulement de tambour) : disque neutre, sans visage.
func set_unknown() -> void:
	disc_color = Color(0.22, 0.22, 0.3)
	_emoji.visible = false


func set_mark(mark: Mark) -> void:
	_mark.visible = mark != Mark.NONE
	if mark != Mark.NONE:
		_mark_icon.texture = MARK_ICONS[mark]
		_mark_disc.color = MARK_COLORS[mark]


func emoji_node() -> Control:
	return _emoji


func mark_node() -> Control:
	return _mark
