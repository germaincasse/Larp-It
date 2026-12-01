class_name AccusationPill
extends PanelContainer
## Une accusation de la fin de manche : qui a designe qui comme larpeur, puis le verdict
## (juste, faux, personne designe). Le bord prend la couleur du verdict quand il tombe.

const VERDICT_ICONS := {
	AvatarDot.Mark.RIGHT: preload("res://assets/icons/lucide/circle-check.svg"),
	AvatarDot.Mark.WRONG: preload("res://assets/icons/lucide/circle-x.svg"),
	AvatarDot.Mark.UNKNOWN: preload("res://assets/icons/lucide/circle-question-mark.svg"),
}
const NEUTRAL_BORDER := Color(1, 1, 1, 0.14)

var verdict := AvatarDot.Mark.UNKNOWN

@onready var _accuser: AvatarDot = %Accuser
@onready var _accuser_name: Label = %AccuserName
@onready var _target: AvatarDot = %Target
@onready var _target_name: Label = %TargetName
@onready var _verdict: TextureRect = %Verdict
@onready var _style: StyleBoxFlat = get_theme_stylebox(&"panel") as StyleBoxFlat


## `suspect` : 0 si le votant n'a designe personne.
func setup(voter: int, suspect: int, larper: int) -> void:
	_accuser.set_player(voter)
	_accuser_name.text = Net.player_name(voter)
	if suspect != 0 and Net.players.has(suspect):
		_target.set_player(suspect)
		_target_name.text = Net.player_name(suspect)
		_target_name.add_theme_color_override("font_color", Net.player_color(suspect).lightened(0.35))
	else:
		_target.set_unknown()
		_target_name.text = "?"
		_target_name.remove_theme_color_override("font_color")
	if suspect == 0:
		verdict = AvatarDot.Mark.UNKNOWN
	else:
		verdict = AvatarDot.Mark.RIGHT if suspect == larper else AvatarDot.Mark.WRONG
	_verdict.texture = VERDICT_ICONS[verdict]
	_verdict.modulate = AvatarDot.MARK_COLORS[verdict].lightened(0.2)
	hide_verdict()
	visible = true


func hide_verdict() -> void:
	_verdict.scale = Vector2.ZERO
	if _style != null:
		_style.border_color = NEUTRAL_BORDER


## Le verdict tombe : icone qui rebondit, bord colore.
func show_verdict(animate: bool) -> void:
	if _style != null:
		_style.border_color = AvatarDot.MARK_COLORS[verdict]
	_verdict.pivot_offset = _verdict.size / 2.0
	if not animate:
		_verdict.scale = Vector2.ONE
		return
	var tween := _verdict.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_verdict, "scale", Vector2.ONE, 0.35).from(Vector2.ZERO)
