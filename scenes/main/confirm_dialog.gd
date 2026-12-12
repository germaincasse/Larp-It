class_name ConfirmDialog
extends CanvasLayer
## Petite fenetre "vraiment ?" avant une action qu'on ne rattrape pas (quitter la partie,
## fermer le jeu). Une question courte et deux boutons ; Echap ou un clic a cote annule.
##   ConfirmDialog.ask(self, "Leave the game?", "Leave", Net.leave)

const SCENE := preload("res://scenes/main/confirm_dialog.tscn")

signal confirmed
signal cancelled

@onready var _question: Label = %Question
@onready var _confirm: Button = %ConfirmButton
@onready var _cancel: Button = %CancelButton
@onready var _dim: Control = %Dim

## Mode de souris a remettre si on annule (la fenetre libere la souris pour qu'on clique).
var _mouse_before := Input.MOUSE_MODE_VISIBLE


## Ouvre la question par-dessus tout ; `on_confirm` est appele si le joueur confirme.
## `icon` remplace celle du bouton de confirmation (sortie par defaut).
static func ask(from: Node, question: String, confirm_text: String, on_confirm: Callable, icon: Texture2D = null) -> ConfirmDialog:
	var dialog: ConfirmDialog = SCENE.instantiate()
	from.get_tree().root.add_child(dialog)
	dialog._question.text = question
	dialog._confirm.text = confirm_text
	if icon != null:
		dialog._confirm.icon = icon
	dialog.confirmed.connect(on_confirm)
	return dialog


func _ready() -> void:
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("ui_click")
	# Habillage Office (comme la confirmation du menu Echap) : carte blanche, action en rouge.
	($Root as Control).theme = Office.theme()
	var style := Office.floating(Office.WHITE)
	style.set_content_margin_all(30)
	($Root/Center/Panel as PanelContainer).add_theme_stylebox_override("panel", style)
	_question.theme_type_variation = &""
	_question.add_theme_font_override("font", Office.font(700))
	_question.add_theme_color_override("font_color", Office.INK)
	_cancel.theme_type_variation = &""
	_cancel.icon = null
	_confirm.theme_type_variation = &"Danger"
	_confirm.add_theme_constant_override("icon_max_width", 24)
	_confirm.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		queue_free()
		confirmed.emit())
	_cancel.pressed.connect(_on_cancel)
	_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_on_cancel())
	# Une partie qui se termine entre-temps (hote parti) rend la question sans objet.
	Net.session_ended.connect(func(_reason: String) -> void: queue_free())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_mouse") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_cancel()


func _on_cancel() -> void:
	Sfx.play("ui_click")
	Input.mouse_mode = _mouse_before
	queue_free()
	cancelled.emit()
