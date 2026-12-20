extends "res://tests/test_case.gd"
## autoloads/gamepad.gd : chaque bouton rejoue un clic ou une action. Le runner n'a pas de manette :
## on appelle le suivi des boutons (_update) directement, et un noeud note ce que le jeu recoit.


class Listener extends Node:
	var seen: Array[InputEvent] = []

	func _input(event: InputEvent) -> void:
		seen.append(event)


func _press(pad: Node, listener: Listener, id: int, pressed: bool, free: bool) -> Array[InputEvent]:
	listener.seen = []
	pad._update(id, pressed, free)
	Input.flush_buffered_events()
	return listener.seen


func test_buttons_replay_clicks_and_actions() -> void:
	var pad := autoload("Gamepad")
	var listener := Listener.new()
	pad.add_child(listener)

	var jump := _press(pad, listener, JOY_BUTTON_A, true, false)
	ok(jump.size() == 1 and jump[0].is_action_pressed(&"jump"), "A saute quand on marche")
	ok(Input.is_action_pressed(&"jump"), "saut tenu")
	# La souris se libere pendant l'appui : c'est toujours le saut qu'on relache, pas un clic.
	_press(pad, listener, JOY_BUTTON_A, false, true)
	ok(not Input.is_action_pressed(&"jump"), "saut relache")

	var click := _press(pad, listener, JOY_BUTTON_A, true, true)
	ok(click.size() == 1 and click[0] is InputEventMouseButton and click[0].button_index == MOUSE_BUTTON_LEFT, "A clique quand le curseur est libre")
	_press(pad, listener, JOY_BUTTON_A, false, true)
	ok((_press(pad, listener, JOY_BUTTON_A, true, true)[0] as InputEventMouseButton).double_click, "deux appuis rapides : double clic")
	_press(pad, listener, JOY_BUTTON_A, false, true)

	pad.active = true
	var back := _press(pad, listener, JOY_BUTTON_B, true, true)
	ok(back[0].is_action_pressed(&"toggle_mouse") and back[0].is_action_pressed(&"ui_cancel"), "B ferme : Echap, une seule fois")
	eq(back.size(), 1, "B : un seul evenement")
	ok(pad.active, "un Echap rejoue n'est pas une touche du clavier")
	_press(pad, listener, JOY_BUTTON_B, false, true)

	ok(_press(pad, listener, pad.TRIGGER + JOY_AXIS_TRIGGER_LEFT, true, false)[0].is_action_pressed(&"throw"), "gachette gauche : lancer")
	_press(pad, listener, pad.TRIGGER + JOY_AXIS_TRIGGER_LEFT, false, false)

	pad._walk(Vector2(0.0, -0.5))
	near(Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back").y, -0.375, 0.2, "stick a moitie : marche lente")
	pad._walk(Vector2.ZERO)
	ok(not Input.is_action_pressed(&"move_forward"), "stick relache")
	listener.free()


func test_prompts_follow_the_last_device() -> void:
	var pad := autoload("Gamepad")
	pad._set_active(true)
	eq(autoload("TextChat").key_label(&"chat_open"), "↑", "rappel du chat a la manette")
	eq(TalkHud.key_label(&"talk_phone"), "Y", "rappel du telephone")
	# Chaque action du jeu se fait a la manette : un bouton, ou le menu radial pour les objets.
	for action: StringName in InputMap.get_actions():
		if not String(action).begins_with("ui_") and not String(action).begins_with("slot_"):
			ok(pad.label(action) != "", "aucun bouton pour %s" % action)
	var key := InputEventKey.new()
	key.keycode = KEY_M
	key.pressed = true
	pad._input(key)
	eq(autoload("TextChat").key_label(&"toggle_mute"), "M", "une touche du clavier : rappels du clavier")


## Le stick amene le curseur sur un controle, la gachette le tient, et l'interface reagit comme a la souris.
func test_stick_and_trigger_drive_the_interface() -> void:
	var pad := autoload("Gamepad")
	var root: Window = pad.get_tree().root
	var button := Button.new()
	var slider := HSlider.new()
	var pressed := [0]
	button.pressed.connect(func() -> void: pressed[0] += 1)
	button.size = Vector2(200, 80)
	slider.position = Vector2(0, 200)
	slider.size = Vector2(400, 40)
	root.add_child(button)
	root.add_child(slider)
	var go := func(to: Vector2) -> void:
		pad._move_cursor((to - root.get_mouse_position()) * root.get_final_transform().get_scale().x)
		Input.flush_buffered_events()
	go.call(Vector2(100, 40))
	near(root.get_mouse_position().distance_to(Vector2(100, 40)), 0.0, 2.0, "curseur sur le bouton")
	for down: bool in [true, false]:
		pad._update(JOY_BUTTON_A, down, true)
		Input.flush_buffered_events()
	eq(pressed[0], 1, "A appuie sur le bouton vise")
	go.call(Vector2(20, 220))
	pad._update(pad.TRIGGER + JOY_AXIS_TRIGGER_RIGHT, true, true)
	Input.flush_buffered_events()
	go.call(Vector2(380, 220))
	pad._update(pad.TRIGGER + JOY_AXIS_TRIGGER_RIGHT, false, true)
	Input.flush_buffered_events()
	ok(slider.value > 80.0, "curseur de reglage tire a la gachette : %s" % slider.value)
	button.free()
	slider.free()
