extends "res://tools/trailer/slides.gd"
## Images de la fenetre "How to play" du menu, a refaire quand l'interface change :
##   SCENE=tutorial film.sh SORTIE intro write wheel research slides larper talk vote scores
## Chaque plan ecrit assets/images/tutorial/PLAN.jpg (le .mov de film.sh ne sert pas).

## Les touches affichees suivent le clavier de ce PC ; les images montrent un QWERTY.
const AZERTY := {"A": "Q", "Z": "W", "Q": "A", "W": "Z"}


func round_intro(event := 5) -> void:
	Game._rpc_phase(Game.Phase.INTRO, 7.5, {"round": 0, "rounds": 2, "scores": {}, "larper_window": 0.0,
		"event": event, "wheel": [event, 20, 7, 9, 19, 34, 14, 17]})


func snap() -> void:
	_arrow.hide()
	if OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(KEY_Q)) == "A":
		for label: Label in get_tree().root.find_children("*", "Label", true, false):
			label.text = AZERTY.get(label.text, label.text)
	await action()
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	picture.save_jpg("res://assets/images/tutorial/%s.jpg" % Args.get_str("shot"), 0.9)


func deck() -> Dictionary:
	return page(5, 4, [text(TITLE, "BLOBFISH", 3), text(BODY, "- it is a fish\n- it is sad\n- same"), image("blobfish", Rect2(0.45, 0.28, 0.5, 0.66))])


## Toute l'equipe devant les lettres : une image du dernier plan du trailer.
func shot_intro() -> void:
	shot_cast()
	await wait(5.0)
	set_process(false)  # notre cadre, plus haut que celui du plan
	cam.look_at_from_position(Vector3(0.0, 2.2, -2.9), Vector3(0.0, 2.0, 6.5))
	await snap()


func shot_write() -> void:
	room = OFFICE.instantiate()
	add_child(room)
	Game._rpc_phase(Game.Phase.WRITE, 45.0, {"round": 0, "rounds": 2})
	await wait(Game.SEAT_TIME + 0.8)
	room._topic_input.text = "Is soup a drink?"
	room._topic_input.text_changed.emit(room._topic_input.text)  # compteur
	await snap()


func shot_wheel() -> void:
	brief(false, "Creatures of the deep", "Blobfish")
	room = OFFICE.instantiate()
	add_child(room)
	round_intro()
	await wait(6.8)
	await snap()


func shot_research() -> void:
	await at_desk()
	await snap()


func shot_slides() -> void:
	await at_slides("Blobfish", deck())
	await snap()


func shot_larper() -> void:
	var desktop := await at_desk(true)
	await wait(1.5)
	for step: Array in [[3, &"popup_storm"], [5, &"gravity"], [4, &"jumpscare"], [7, &"maxwell"]]:
		desktop._console._on_target_chosen(step[0])
		desktop._console._on_hack_pressed(Game.hack_def(step[1]))
	await wait(6.0)
	await snap()


## Vu d'un pupitre, interface comprise.
func shot_talk() -> void:
	await on_stage(true)
	await wait(0.5)
	throw(4, &"tomato")
	throw(6, &"rose")
	await wait(0.35)
	await snap()


func shot_vote() -> void:
	await on_stage()
	var talks: Array = []
	for id in ids():
		talks.append({"id": id, "subject": SUBJECTS[id - 1]})
	Game._rpc_phase(Game.Phase.VOTE, 95.0, {"talks": talks, "picks": 3})
	ui(true)
	room._camera.make_current()
	await wait(1.2)
	for step: Array in [[3, 0], [5, 1], [6, 2], [SPEAKER, 3]]:
		room._vote_ui._assign(step[0], step[1])
	room._vote_ui._refresh()
	await wait(0.6)
	await snap()


func shot_scores() -> void:
	await on_stage()
	var parts := {1: {"votes": 1100, "airtime": 297, "caught": 400}, 2: {"votes": 350, "airtime": 180, "fooled": 600, "escaped": 300},
		3: {"votes": 950, "airtime": 297, "caught": 400}, 4: {"votes": 700, "airtime": 210}, 5: {"votes": 400, "airtime": 150},
		6: {"votes": 850, "airtime": 297, "caught": 400}, 7: {"votes": 250, "airtime": 120}, 8: {"votes": 600, "airtime": 240}}
	var gains := {}
	var subjects := {}
	for id in ids():
		subjects[id] = SUBJECTS[id - 1]
		gains[id] = parts[id].values().reduce(func(a: int, b: int) -> int: return a + b)
	Game._rpc_phase(Game.Phase.RESULTS, Game.rules.results_time, {"results": {"larper": SPEAKER, "theme": "", "subjects": subjects,
		"talk_points": {}, "rank_votes": {}, "suspect_votes": {1: 2, 3: 2, 4: 6, 5: 6, 6: 2, 7: 4, 8: 6}, "finders": [1, 3, 6],
		"survived": true, "larper_points": 900, "found_points": 400, "gains": gains, "parts": parts, "multiplier": 1}, "scores": gains})
	ui(true)
	room._camera.make_current()
	await wait(0.4)
	room._results_ui._go(4)
	room._results_ui._skip()
	await wait(1.5)
	await snap()
