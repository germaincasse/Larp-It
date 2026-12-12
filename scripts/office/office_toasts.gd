class_name OfficeToasts
extends VBoxContainer
## Notifications en haut a gauche (« fernweh · joined the meeting ») qui s'effacent seules.

const LIFE := 5.0
const MAX := 3


func _init() -> void:
	theme = Office.theme()
	add_theme_constant_override("separation", 12)
	position = Vector2(24, 78)
	custom_minimum_size.x = 450
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func push(who: String, text: String, app := "Larp Messenger") -> void:
	var toast := Office.panel(Office.box(Color(Office.PANEL, 0.96), 15, Office.BORDER, 2, Vector2(18, 12)))
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := Office.vbox(3)
	var head := Office.hbox(12)
	var name := Office.label(who, 17, 600)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(name)
	head.add_child(Office.label(app, 17, 400, Office.MUTED))
	column.add_child(head)
	column.add_child(Office.label(text, 21))
	toast.add_child(column)
	add_child(toast)
	while get_child_count() > MAX:
		get_child(0).free()
	var tween := toast.create_tween()
	tween.tween_interval(LIFE)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(toast.queue_free)
