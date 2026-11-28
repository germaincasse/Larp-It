class_name Leaderboard
extends PanelContainer
## Classement en direct, au centre de l'ecran tant que Tab (action "leaderboard") est
## maintenue : score de la partie.

const ROW_SCENE := preload("res://scenes/lobby/player_row.tscn")

var _rows: VBoxContainer


func _ready() -> void:
	theme_type_variation = &"HudPanel"
	Glass.apply(self, Glass.STYLES[&"HudPanel"])
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(560, 0)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "Leaderboard"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"Heading2"
	title.add_theme_font_size_override("font_size", 34)
	box.add_child(title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	box.add_child(_rows)
	Net.players_changed.connect(func() -> void:
		if visible:
			_fill())
	hide()


func _process(_delta: float) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var held := Input.is_action_pressed(&"leaderboard") and not (focus is LineEdit or focus is TextEdit)
	if held == visible:
		return
	visible = held
	if held:
		_fill()


func _fill() -> void:
	var ids := Game.ranking()
	for child in _rows.get_children():
		child.queue_free()
	for id in ids:
		var row := ROW_SCENE.instantiate() as PlayerRow
		_rows.add_child(row)
		row.set_player(id, "", str(Game.score_of(id)))
