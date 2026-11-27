extends Node
## Scene principale : affiche l'ecran qui correspond a l'etat du jeu.
##   pas de session reseau          -> menu
##   LOBBY, INTRO, RESEARCH         -> le CDI (salle des PC)
##   TALK_INTRO ... FINAL           -> la scene de conference
## Les ecrans sont des scenes completes, remplacees avec un fondu.

@export var menu_scene: PackedScene
@export var cdi_scene: PackedScene
@export var stage_scene: PackedScene
## Duree du fondu au noir entre deux ecrans, en secondes.
@export var fade_time: float = 0.25

var _current_scene: PackedScene
var _switching := false

@onready var _screen: Node = %Screen
@onready var _fade: ColorRect = %Fade
@onready var _toast: PanelContainer = %Toast
@onready var _toast_label: Label = %ToastLabel


func _ready() -> void:
	_toast.visible = false
	_fade.color.a = 0.0
	Net.session_started.connect(_refresh_screen)
	Net.session_ended.connect(_on_session_ended)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh_screen())
	_show(menu_scene, false)


func _wanted_scene() -> PackedScene:
	if not Net.is_active():
		return menu_scene
	match Game.phase:
		Game.Phase.LOBBY, Game.Phase.INTRO, Game.Phase.RESEARCH:
			return cdi_scene
		_:
			return stage_scene


func _refresh_screen() -> void:
	var wanted := _wanted_scene()
	if wanted != _current_scene:
		_show(wanted, true)


func _on_session_ended(reason: String) -> void:
	_refresh_screen()
	if not reason.is_empty():
		show_toast(reason)


func _show(scene: PackedScene, with_fade: bool) -> void:
	_current_scene = scene
	if _switching:
		return  # le fondu en cours chargera la scene la plus recente
	_switching = true
	if with_fade:
		Sfx.play("phase_whoosh", -8.0)
		await create_tween().tween_property(_fade, "color:a", 1.0, fade_time).finished
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var loaded: PackedScene = null
	while loaded != _current_scene:
		loaded = _current_scene
		for child in _screen.get_children():
			_screen.remove_child(child)
			child.queue_free()
		_screen.add_child(loaded.instantiate())
		await get_tree().process_frame
	if with_fade:
		await create_tween().tween_property(_fade, "color:a", 0.0, fade_time).finished
	_switching = false


## Petit message en bas de l'ecran (erreur reseau, joueur parti...).
func show_toast(text: String, duration: float = 4.0) -> void:
	_toast_label.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	Sfx.play("ui_error", -6.0)
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(_toast.hide)
