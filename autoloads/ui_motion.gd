extends Node
## Mouvement de toute l'interface (autoload UiMotion), branche sur node_added comme Sfx et
## Glass : les boutons gonflent au survol, s'ecrasent au clic et rebondissent au relachement ;
## les panneaux de verre (Glass.STYLES, sauf les OsWindow qui ont leur propre ouverture)
## rebondissent en apparaissant, en cascade quand plusieurs arrivent dans la meme image.
## Seulement l'echelle, jamais modulate : le verre ne suit pas modulate.
## Les boutons bougent par offset_transform_scale en "visuel seulement" : leur zone de clic ne
## change jamais. Avant, un bouton ecrase au clic annulait le clic si la souris bougeait d'un
## pixel pres du bord (pave tactile, Steam Deck : retour du playtest 2026-12).

## Gain au survol en pixels de largeur : un bouton large ne gonfle pas plus qu'un petit.
const HOVER_PX := 12.0
const HOVER_MAX := 1.08
const PRESS := 0.9
const POP_FROM := 0.86
const STAGGER := 0.035
const STAGGER_MAX := 0.2

var _burst := 0
var _burst_frame := -1


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_hook_button(node)
	elif node is Control and not (node is OsWindow) and Glass.STYLES.has((node as Control).theme_type_variation):
		_hook_panel(node)


func _hook_button(button: BaseButton) -> void:
	button.offset_transform_enabled = true
	button.offset_transform_visual_only = true
	if button.pivot_offset != Vector2.ZERO:  # la scene a choisi son point de pivot
		button.offset_transform_pivot_ratio = Vector2.ZERO
		button.offset_transform_pivot = button.pivot_offset
	else:
		button.offset_transform_pivot = Vector2.ZERO
		button.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	var hover := func() -> float: return minf(HOVER_MAX, 1.0 + HOVER_PX / maxf(button.size.x, 1.0))
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			_press_to(button, hover.call(), 0.18, Tween.TRANS_BACK))
	button.mouse_exited.connect(func() -> void: _press_to(button, 1.0, 0.2, Tween.TRANS_BACK))
	button.button_down.connect(func() -> void: _press_to(button, PRESS, 0.06, Tween.TRANS_QUAD))
	button.button_up.connect(func() -> void:
		_press_to(button, hover.call() if button.is_hovered() else 1.0, 0.45, Tween.TRANS_ELASTIC))
	# Cache en plein clic (la fenetre se ferme) : il ne doit pas revenir ecrase.
	button.visibility_changed.connect(func() -> void:
		_kill(button)
		button.offset_transform_scale = Vector2.ONE)


## Echelle visuelle d'un bouton (offset_transform_scale) : sa zone de clic ne bouge pas.
func _press_to(button: BaseButton, factor: float, time: float, trans: Tween.TransitionType) -> void:
	_kill(button)
	var tween := button.create_tween().set_trans(trans).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "offset_transform_scale", Vector2(factor, factor), time)
	button.set_meta(&"ui_tween", tween)


func _hook_panel(panel: Control) -> void:
	_center_pivot(panel)
	panel.visibility_changed.connect(func() -> void:
		if panel.is_visible_in_tree():
			_pop(panel))
	if panel.is_visible_in_tree():
		_pop(panel)


func _pop(panel: Control) -> void:
	var tween: Tween = panel.get_meta(&"ui_tween") if panel.has_meta(&"ui_tween") else null
	# Deja en train de rebondir, ou le script du panneau anime lui-meme son echelle (part de 0).
	if (tween != null and tween.is_running()) or panel.scale.length_squared() < 0.01:
		return
	var frame := Engine.get_process_frames()
	if frame != _burst_frame:
		_burst_frame = frame
		_burst = 0
	var delay := minf(_burst * STAGGER, STAGGER_MAX)
	_burst += 1
	var target := panel.scale
	panel.scale = target * POP_FROM
	_scale_to(panel, target, 0.35, Tween.TRANS_BACK, delay)


func _scale_to(control: Control, target: Vector2, time: float, trans: Tween.TransitionType, delay := 0.0) -> void:
	_kill(control)
	var tween := control.create_tween().set_trans(trans).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", target, time).set_delay(delay)
	control.set_meta(&"ui_tween", tween)


func _kill(control: Control) -> void:
	var tween: Tween = control.get_meta(&"ui_tween") if control.has_meta(&"ui_tween") else null
	if tween != null:
		tween.kill()


## Grossit depuis le centre, sauf si la scene a deja choisi son point de pivot.
func _center_pivot(control: Control) -> void:
	if control.pivot_offset == Vector2.ZERO:
		var center := func() -> void: control.pivot_offset = control.size / 2.0
		control.resized.connect(center)
		center.call()  # taille deja connue : resized est parti avant node_added
