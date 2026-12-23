extends Node
## Manette (autoload Gamepad) : Steam Deck, ou une manette Xbox sur PC. Les ecrans et les scenes sont
## faits pour la souris et le clavier ; ici chaque bouton rejoue le clic ou l'action du jeu, et les
## sticks la souris. Aucune scene n'a donc a connaitre la manette.
##   souris tenue par le jeu (on marche, on regarde) : stick gauche = marcher, droit = regarder ;
##   curseur libre (menus, bureau, vote) : stick gauche = curseur, droit = defiler, A = clic, B = Echap.
## Tant que la manette sert (`active`), les rappels de touches montrent ses boutons (TextChat.key_label,
## TalkHud.key_label) et un champ de texte ouvre le clavier de Steam.

const CURSORS := preload("res://assets/ui/cursor_theme.tres")
## Numero de peripherique des evenements rejoues, pour les reconnaitre de ceux d'une vraie souris.
const REPLAY := 77
const DEADZONE := 0.2
## Vitesses a fond : regard en pixels de souris par seconde, curseur en hauteurs d'ecran par
## seconde, defilement en crans de molette par seconde.
const LOOK_SPEED := 1300.0
const CURSOR_SPEED := 1.1
const SCROLL_SPEED := 14.0
const DOUBLE_CLICK := 0.4
## Plus petit texte sur Steam Deck, en pixels du jeu : 12 px sur son ecran, ce que Valve conseille (9 au moins).
const DECK_MIN_FONT := 18

## Bouton -> actions du jeu. Deux actions sur un bouton ne servent jamais en meme temps (public ou orateur).
const ACTIONS := {
	JOY_BUTTON_A: [&"jump"],
	JOY_BUTTON_B: [&"talk_sit"],
	JOY_BUTTON_X: [&"talk_question", &"talk_clear"],
	JOY_BUTTON_Y: [&"talk_phone"],
	JOY_BUTTON_LEFT_SHOULDER: [&"radial_menu", &"talk_prev_slide"],
	JOY_BUTTON_RIGHT_SHOULDER: [&"aim", &"talk_next_slide"],
	JOY_BUTTON_LEFT_STICK: [&"talk_phone_turn"],
	JOY_BUTTON_RIGHT_STICK: [&"talk_end"],
	JOY_BUTTON_START: [&"toggle_mouse"],
	JOY_BUTTON_BACK: [&"leaderboard"],
	JOY_BUTTON_DPAD_UP: [&"chat_open"],
	JOY_BUTTON_DPAD_DOWN: [&"toggle_mute", &"push_to_talk"],  # l'un ou l'autre, selon Profile.push_to_talk
}
## Boutons -> bouton de souris : toujours, puis seulement quand le curseur est libre.
const CLICKS := {JOY_BUTTON_DPAD_LEFT: MOUSE_BUTTON_WHEEL_UP, JOY_BUTTON_DPAD_RIGHT: MOUSE_BUTTON_WHEEL_DOWN}
const FREE_CLICKS := {JOY_BUTTON_A: MOUSE_BUTTON_LEFT, JOY_BUTTON_X: MOUSE_BUTTON_RIGHT}
const TRIGGER := 100
const TRIGGERS := {JOY_AXIS_TRIGGER_RIGHT: MOUSE_BUTTON_LEFT, JOY_AXIS_TRIGGER_LEFT: MOUSE_BUTTON_RIGHT}
## Noms Xbox, que Valve accepte sur Steam Deck ; une fleche est celle de la croix directionnelle.
const NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_START: "Menu", JOY_BUTTON_BACK: "View",
	JOY_BUTTON_DPAD_UP: "↑", JOY_BUTTON_DPAD_DOWN: "↓",
}

## La manette est le dernier appareil utilise.
var active := false

## Vrai sur Steam Deck : Steam pose cette variable pour les jeux qu'il y lance.
var _deck := OS.get_environment("SteamDeck") == "1"
## Bouton (ou gachette, decalee de TRIGGER) tenu -> evenements a relacher avec lui.
var _held := {}
var _buttons_down := 0
var _cursor := Vector2.ZERO
var _scroll := 0.0
var _last_click := {}
var _walking := false
var _pointer: TextureRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	# Godot relie aussi la manette aux actions ui_* : B fermerait deux fois, une par lui, une par ici.
	for action in InputMap.get_actions():
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				InputMap.action_erase_event(action, event)
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	_pointer = TextureRect.new()
	_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pointer.texture = CURSORS.shapes[0].texture
	_pointer.visible = false
	layer.add_child(_pointer)
	get_tree().root.gui_focus_changed.connect(_open_keyboard)
	if _deck:
		get_tree().node_added.connect(_enlarge)
		_set_active.call_deferred(true)  # des le premier ecran, avant tout appui


func _enlarge(node: Node) -> void:
	var control := node as Control
	if control == null:
		return
	for item: StringName in [&"font_size", &"normal_font_size", &"bold_font_size"]:
		if control.has_theme_font_size_override(item) and control.get_theme_font_size(item) < DECK_MIN_FONT:
			control.add_theme_font_size_override(item, DECK_MIN_FONT)


func _input(event: InputEvent) -> void:
	if event.device == REPLAY or event.has_meta(&"replay") or not active or SteamService.keyboard_open:
		return
	# Le pave tactile du Deck est une souris : seul un vrai clavier y reprend la main.
	if event is InputEventKey or (event is InputEventMouseButton and not _deck):
		_set_active(false)


func _process(delta: float) -> void:
	# Fenetre en arriere-plan : comme si toutes les manettes etaient debranchees, tout est relache.
	var pads: Array = Input.get_connected_joypads() if DisplayServer.window_is_focused() else []
	var free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	for button: JoyButton in ACTIONS.keys() + CLICKS.keys():
		_update(button, pads.any(func(pad: int) -> bool: return Input.is_joy_button_pressed(pad, button)), free)
	for axis: JoyAxis in TRIGGERS:
		_update(TRIGGER + axis, pads.any(func(pad: int) -> bool: return Input.get_joy_axis(pad, axis) > 0.5), free)
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for pad: int in pads:
		left += _stick(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
		right += _stick(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if left != Vector2.ZERO or right != Vector2.ZERO:
		_set_active(true)
	_walk(Vector2.ZERO if free else left)
	if not free and right != Vector2.ZERO:
		_move_mouse(get_tree().root.get_mouse_position(), right * right.length() * LOOK_SPEED * delta)
	elif free:
		_move_cursor(left * left.length() * CURSOR_SPEED * get_tree().root.size.y * delta)
		_scroll_by(right.y * SCROLL_SPEED * delta)
	_pointer.visible = active and free
	_pointer.position = get_tree().root.get_mouse_position() - Vector2(CURSORS.shapes[0].hotspot)


## Nom du bouton qui fait `action`, "" si la manette ne sert pas.
func label(action: StringName) -> String:
	if not active:
		return ""
	if action in [&"grab", &"talk_draw"]:
		return "RT"
	if action == &"throw":
		return "LT"
	if action.begins_with("move_"):
		return "L stick"
	for button: JoyButton in ACTIONS:
		if action in ACTIONS[button]:
			return NAMES[button]
	return ""


func _set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	Profile.bindings_changed.emit()  # les rappels de touches se refont


func _stick(pad: int, x: JoyAxis, y: JoyAxis) -> Vector2:
	var raw := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
	return raw.normalized() * clampf(inverse_lerp(DEADZONE, 0.95, raw.length()), 0.0, 1.0)


## Suit un bouton : a l'appui, envoie ce qu'il fait a cet instant ; au relachement, relache la meme
## chose, meme si la souris a change de mode entre les deux.
func _update(id: int, pressed: bool, free: bool) -> void:
	if pressed == _held.has(id):
		return
	if pressed:
		_set_active(true)
		_held[id] = _events(id, free)
	for event: InputEvent in _held[id]:
		_send(event, pressed)
	if not pressed:
		_held.erase(id)


func _events(id: int, free: bool) -> Array[InputEvent]:
	var click := MOUSE_BUTTON_NONE
	if id >= TRIGGER:
		click = TRIGGERS[id - TRIGGER]
	elif CLICKS.has(id):
		click = CLICKS[id]
	elif free and FREE_CLICKS.has(id):
		click = FREE_CLICKS[id]
	if click != MOUSE_BUTTON_NONE:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = click
		# Une gachette prend ou lance, meme si le joueur a mis ces actions sur une touche du clavier.
		var action := &"grab" if click == MOUSE_BUTTON_LEFT else &"throw"
		if id >= TRIGGER and not InputMap.event_is_action(mouse, action):
			return [mouse, _action(action)]
		return [mouse]
	if free and id == JOY_BUTTON_B:
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.physical_keycode = KEY_ESCAPE
		return [escape]
	var events: Array[InputEvent] = []
	for action: StringName in ACTIONS[id]:
		if action != (&"toggle_mute" if Profile.push_to_talk else &"push_to_talk"):
			events.append(_action(action))
	return events


func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	return event


func _send(template: InputEvent, pressed: bool) -> void:
	var event: InputEvent = template.duplicate()
	event.device = REPLAY
	if event is InputEventKey:  # ui_cancel n'accepte que le peripherique du clavier
		event.device = InputEvent.DEVICE_ID_KEYBOARD
		event.set_meta(&"replay", true)
	event.set(&"pressed", pressed)
	var mouse := event as InputEventMouseButton
	if mouse != null:
		var mask := 1 << (mouse.button_index - 1)
		_buttons_down = _buttons_down | mask if pressed else _buttons_down & ~mask
		if pressed:
			var now := Time.get_ticks_msec()
			mouse.double_click = now - int(_last_click.get(mouse.button_index, -10000)) < DOUBLE_CLICK * 1000.0
			_last_click[mouse.button_index] = now
		_place(mouse, get_tree().root.get_mouse_position())
		if not pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			_reopen_keyboard.call_deferred()
	Input.parse_input_event(event)


func _move_cursor(step: Vector2) -> void:
	if step == Vector2.ZERO:
		return
	var root := get_tree().root
	var at := root.get_mouse_position()
	if _cursor.distance_to(at) > 2.0:  # la vraie souris, ou la scene, a bouge le curseur
		_cursor = at
	_cursor = (_cursor + step / root.get_final_transform().get_scale().x).clamp(Vector2.ZERO, root.get_visible_rect().size - Vector2.ONE)
	root.warp_mouse(_cursor)
	_move_mouse(_cursor, step)


## Mouvement de souris rejoue : celui que le systeme envoie apres warp_mouse ignore les boutons tenus
## par la manette, une fenetre ne se deplacerait pas.
func _move_mouse(at: Vector2, relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.device = REPLAY
	motion.relative = relative
	motion.screen_relative = relative
	_place(motion, at)
	Input.parse_input_event(motion)


func _place(mouse: InputEventMouse, at: Vector2) -> void:
	mouse.position = get_tree().root.get_final_transform() * at
	mouse.global_position = mouse.position
	mouse.button_mask = _buttons_down


func _scroll_by(notches: float) -> void:
	_scroll = _scroll + notches if notches != 0.0 else 0.0
	while absf(_scroll) >= 1.0:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN if _scroll > 0.0 else MOUSE_BUTTON_WHEEL_UP
		_scroll -= signf(_scroll)
		_send(wheel, true)
		_send(wheel, false)


## Le stick gauche pousse les actions de marche, avec sa force. Au repos, rien : le clavier garde les siennes.
func _walk(stick: Vector2) -> void:
	if stick == Vector2.ZERO and not _walking:
		return
	_walking = stick != Vector2.ZERO
	var strengths := {&"move_left": -stick.x, &"move_right": stick.x, &"move_forward": -stick.y, &"move_back": stick.y}
	for action: StringName in strengths:
		if strengths[action] > 0.0:
			Input.action_press(action, strengths[action])
		else:
			Input.action_release(action)


# --- Clavier a l'ecran --------------------------------------------------------

## Un champ de texte prend le clavier : Steam ouvre le sien a cote (demande par Valve pour "Verified").
func _open_keyboard(focus: Control) -> void:
	if not active or not (focus is LineEdit or focus is TextEdit) or not bool(focus.get(&"editable")):
		return
	var area := get_tree().root.get_final_transform() * focus.get_global_rect()
	SteamService.show_keyboard(area, focus is TextEdit)


## Clavier ferme, puis nouveau clic dans le champ qui a deja le focus : on le rouvre.
func _reopen_keyboard() -> void:
	var focus := get_tree().root.gui_get_focus_owner()
	if focus != null and focus.get_global_rect().has_point(get_tree().root.get_mouse_position()):
		_open_keyboard(focus)
