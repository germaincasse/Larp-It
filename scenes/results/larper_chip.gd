class_name LarperChip
extends PanelContainer
## Le larpeur d'une manche, sur l'ecran final : son portrait, son nom, et en dessous une
## pastille par votant, marquee juste ou fausse (qui l'avait demasque).

@onready var _round: Label = %Round
@onready var _portrait: AvatarDot = %Portrait
@onready var _name: Label = %Name
@onready var _dots: HBoxContainer = %Dots

var _shown_dots: Array[AvatarDot] = []


## `entry` : une manche de Game.larper_history.
func setup(round_number: int, rounds: int, entry: Dictionary) -> void:
	var larper := int(entry.get("larper", 0))
	_round.text = tr("ROUND %d / %d") % [round_number, rounds]
	_portrait.set_player(larper)
	_name.text = Net.player_name(larper)
	_name.add_theme_color_override("font_color", Net.player_color(larper).lightened(0.3))
	var votes: Dictionary = entry.get("suspect_votes", {})
	var voters: Array[int] = []
	for voter: int in votes:
		if voter != larper and Net.players.has(voter):
			voters.append(voter)
	voters.sort()
	_shown_dots.clear()
	var dots := _dots.get_children()
	for i in dots.size():
		var dot := dots[i] as AvatarDot
		dot.visible = i < voters.size()
		if not dot.visible:
			continue
		dot.set_player(voters[i])
		var suspect := int(votes[voters[i]])
		dot.set_mark(AvatarDot.Mark.UNKNOWN if suspect == 0 else
			(AvatarDot.Mark.RIGHT if suspect == larper else AvatarDot.Mark.WRONG))
		_shown_dots.append(dot)
	_dots.visible = not _shown_dots.is_empty()
	visible = true


## Arrivee : la carte rebondit, puis les pastilles des votants une a une.
func play_in(tween: Tween, delay: float) -> void:
	pivot_offset = size / 2.0
	modulate.a = 0.0
	scale = Vector2.ONE * 0.7
	tween.parallel().tween_property(self, "modulate:a", 1.0, 0.2).set_delay(delay)
	tween.parallel().tween_property(self, "scale", Vector2.ONE, 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	for i in _shown_dots.size():
		var mark := _shown_dots[i].mark_node()
		mark.pivot_offset = mark.size / 2.0
		mark.scale = Vector2.ZERO
		tween.parallel().tween_property(mark, "scale", Vector2.ONE, 0.25).set_delay(delay + 0.3 + i * 0.07) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func show_now() -> void:
	modulate.a = 1.0
	scale = Vector2.ONE
	for dot in _shown_dots:
		dot.mark_node().scale = Vector2.ONE
