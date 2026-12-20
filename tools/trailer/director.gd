extends Node
## Tourne les plans du trailer dans les vraies salles du jeu, sans joueurs ni reseau : huit faux
## joueurs, les memes phases que l'hote envoie (Game._rpc_phase), et une camera a nous.
## Lancer par tools/trailer/film.sh (un plan = un lancement avec --write-movie).
## La ligne "ACTION n" donne l'image ou le plan commence vraiment (avant : mise en place).

const STAGE := preload("res://scenes/phases/stage_phase.tscn")
const OFFICE := preload("res://scenes/phases/cdi_phase.tscn")
const DESKTOP := preload("res://scenes/desktop/desktop.tscn")
const ME := 1
const SPEAKER := 2  ## le larpeur du trailer
const LONG := 900.0  ## duree de phase : aucun chrono ne finit pendant un plan
## Meme equipe que sur la page Steam. color : index de Net.PLAYER_COLORS.
const CAST: Array[Dictionary] = [
	{"name": "pigeonfacts", "color": 5, "hat": "headphones", "emoji": "nerd"},
	{"name": "notabadger", "color": 0, "hat": "tophat", "emoji": "hot"},
	{"name": "Gremlina", "color": 3, "hat": "mushroom", "emoji": "zany"},
	{"name": "BigStapler", "color": 2, "hat": "hardhat", "emoji": "grin"},
	{"name": "WaffleTax", "color": 4, "hat": "duck", "emoji": "starstruck"},
	{"name": "couchwizard", "color": 7, "hat": "wizard", "emoji": "eyeroll"},
	{"name": "oatmilkdan", "color": 6, "hat": "devil", "emoji": "smug"},
	{"name": "mildsalsa", "color": 1, "hat": "cone", "emoji": "cool"},
]
const SUBJECTS := ["Emu War", "Blobfish", "Is soup a drink?", "Competitive napping", "Mothman",
	"Moon landing catering", "Haunted fax machines", "Medieval dentistry"]

const PAGE_URL := "http://www.fishfacts-weekly.com/blobfish"
const PAGE: Array[Dictionary] = [
	{"type": "p", "text": "The [b]blobfish[/b] lives in the deep, cold sea, where almost nobody goes to check on it. Down there it looks like a normal fish. Pulled up to the surface, it looks like a Monday morning."},
	{"type": "h", "level": 2, "text": "Why is it like this?"},
	{"type": "p", "text": "At great depth the water pressure holds its body in shape. It has very little muscle and no swim bladder, so without that pressure it simply gives up."},
	{"type": "h", "level": 2, "text": "Daily routine"},
	{"type": "li", "text": "Floats just above the sea floor."},
	{"type": "li", "text": "Waits for food to drift by."},
	{"type": "li", "text": "Does not chase anything, ever."},
	{"type": "h", "level": 2, "text": "Awards"},
	{"type": "p", "text": "It once won a public vote for the ugliest animal in the world. It did not attend the ceremony."},
	{"type": "p", "text": "Scientists still know very little about how it lives, which makes it a terrible topic to present to eight colleagues with tomatoes."},
]
const NOTES := "- deep sea, very cold\n- no muscles?? mood\n- voted ugliest animal\n- DO NOT say 'it is a fish' again\n"

var room: Node
var cam: Camera3D
var pos := Vector3.ZERO
var look := Vector3.FORWARD
var fov := 50.0
var roll := 0.0
var shake := 0.0  ## secousse, en metres ; retombe toute seule
var handheld := 0.012  ## tremblement de camera a l'epaule, en metres
var own: Avatar  ## notre bonhomme : le jeu le cache (vue premiere personne), on le remontre
var _t := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	seed(7)
	_noise.frequency = 0.6
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Music"), true)
	HiddenBrowser.set(&"_starting", true)  # pas de Chromium cache pendant un tournage
	if Net.host_enet(Args.get_int("port", 24999)) != OK:
		push_error("Port pris : un autre tournage tourne deja ?")
		get_tree().quit(1)
		return
	for i in CAST.size():
		Net.players[i + 1] = {"id": i + 1, "name": CAST[i].name, "color_index": CAST[i].color,
			"color": Net.PLAYER_COLORS[CAST[i].color], "hat": CAST[i].hat, "emoji": CAST[i].emoji,
			"steam_id": 0, "bot": false, "twitch": "", "slot": i}
	Net.players_changed.emit()
	cam = Camera3D.new()
	add_child(cam)
	var shot := Args.get_str("shot")
	if shot.begins_with("hack_"):
		await film_hack(StringName(shot.trim_prefix("hack_")))
	elif has_method("shot_" + shot):
		await call("shot_" + shot)
	else:
		push_error("Plan inconnu : %s" % shot)
		get_tree().quit(1)
		return
	print("CUT %d" % Engine.get_process_frames())
	get_tree().quit()


func _process(delta: float) -> void:
	_t += delta
	shake = move_toward(shake, 0.0, delta * 0.9)
	var wobble := Vector3(_noise.get_noise_2d(_t * 2.0, 0.0), _noise.get_noise_2d(_t * 2.0, 50.0), 0.0) * handheld * 4.0
	if shake > 0.0:
		wobble += Vector3(_noise.get_noise_2d(_t * 60.0, 9.0), _noise.get_noise_2d(_t * 60.0, 70.0), 0.0) * shake
	if own != null:
		own.set_body_visible(true)
	cam.fov = fov
	if not pos.is_equal_approx(look):
		cam.look_at_from_position(pos, look, Vector3.UP)
		cam.global_transform = cam.global_transform * Transform3D(Basis(Vector3.BACK, roll), wobble)


# --- Outils ---------------------------------------------------------------------

## Le plan commence : camera deja en place (un tour de _process), puis le top de coupe.
func action() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	print("ACTION %d" % Engine.get_process_frames())


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func frame(p: Vector3, l: Vector3, f: float) -> void:
	pos = p
	look = l
	fov = f


## Mouvement de camera vers (p, l, f) ; ne bloque pas.
func move(p: Vector3, l: Vector3, f: float, time: float, trans := Tween.TRANS_SINE, easing := Tween.EASE_IN_OUT) -> void:
	var tween := create_tween().set_parallel().set_trans(trans).set_ease(easing)
	tween.tween_property(self, ^"pos", p, time)
	tween.tween_property(self, ^"look", l, time)
	tween.tween_property(self, ^"fov", f, time)


func clip(avatar: Avatar, animation: StringName, speed := 1.0, offset := 0.0) -> void:
	var player: AnimationPlayer = avatar.get(&"_anim")
	player.play(animation, 0.15, speed)
	player.seek(offset, true)


func ids() -> Array[int]:
	var list: Array[int] = []
	for i in CAST.size():
		list.append(i + 1)
	return list


func brief(larper: bool, theme: String, subject: String) -> void:
	Game._rpc_brief(larper, theme, subject, subject, 0, "", "")


func round_intro(event := 5) -> void:
	Game._rpc_phase(Game.Phase.INTRO, LONG, {"round": 1, "rounds": 4, "scores": {},
		"larper_window": 60.0, "larper_at": 60.0, "event": event,
		"wheel": [event, 20, 7, 9, 19, 34 % TalkEvents.DEFS.size(), 14, 17]})


## Salle de conference, expose en cours. hud : garder l'interface du jeu a l'ecran.
func on_stage(hud := false, event := 3, speaker := SPEAKER, draw := true) -> void:
	round_intro(event)
	room = STAGE.instantiate()
	add_child(room)
	Game._rpc_phase(Game.Phase.TALK_INTRO, LONG, {"index": 1, "count": 8, "order": ids(),
		"speaker": speaker, "subject": "Blobfish", "image": PackedByteArray()})
	await wait(0.6)  # le public se fabrique en quelques images
	Game._rpc_phase(Game.Phase.TALK, 74.0, {})
	ui(hud)
	room._move_timer = INF  # personne a qui envoyer sa position
	if not hud:
		cam.make_current()
	await wait(0.6)
	if not hud and speaker != ME:
		own = who(ME)
	for label in room.find_children("*", "Label", true, false):
		if (label as Label).text == tr("No image"):
			(label as Label).text = ""
	if draw:
		for stroke in blobfish():
			for i in range(0, stroke[0].size(), 3):
				Game.whiteboard_stroke.emit(stroke[0].slice(i, i + 4), stroke[1], stroke[2], i == 0)


## Salle des PC, tout le monde assis et au travail, sans interface.
func in_office() -> void:
	brief(false, "Deep sea", "Blobfish")
	round_intro()
	room = OFFICE.instantiate()
	add_child(room)
	ui(false)
	cam.make_current()
	for i in CAST.size():
		var avatar: Avatar = room._station_avatar(i)
		avatar.set_typing(true)
	own = room._station_avatar(0)
	await wait(2.0)  # sa camera finit de s'asseoir
	room.set_process(false)


## Un PC en plein ecran, recherche en cours, article ouvert. Renvoie le bureau.
func at_desk(larper := false) -> Desktop:
	brief(larper, "Creatures of the deep", "" if larper else "Blobfish")
	round_intro()
	for id in ids():
		Net.players[id]["bot"] = larper and id != ME  # ecrans animes dans la console du larpeur
	Game._rpc_phase(Game.Phase.RESEARCH, 179.0, {})
	var desktop: Desktop = DESKTOP.instantiate()
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	layer.add_child(desktop)
	room = desktop
	desktop.start_session()
	if not larper:
		desktop.browser._cache[PAGE_URL] = {"kind": "article", "title": "Blobfish", "host": "www.fishfacts-weekly.com",
			"blocks": PAGE, "image": "", "footer": ""}
		desktop.browser.navigate(PAGE_URL)
		desktop._notepad_window.open()
		(desktop._notepad_window.get_node("%Notes") as TextEdit).text = NOTES
	await wait(0.8)
	return desktop


func ui(shown: bool) -> void:
	for layer in room.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = shown


## Zoom net dans une interface : `point` (px) vient au centre de l'ecran, agrandi `scale` fois.
func zoom(layer: CanvasLayer, point: Vector2, scale: float, time: float) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(layer, ^"scale", Vector2.ONE * scale, time)
	tween.tween_property(layer, ^"offset", Vector2(960, 540) - point * scale, time)


func names(shown: bool) -> void:
	for avatar in room.find_children("*", "Node3D", true, false):
		if avatar is Avatar:
			(avatar as Avatar).name_shown = shown


func who(id: int) -> Avatar:
	return room._avatar_of(id)


func throw(id: int, item: StringName, target := Vector3.INF) -> void:
	var definition := Game.throwables.find(item)
	var from := who(id).get_eye_position() + Vector3(0.0, 0.25, 0.0)
	var to: Vector3 = target if target != Vector3.INF else who(Game.speaker_id).get_eye_position()
	from += (to - from).normalized() * 0.8
	Game.item_thrown.emit(id, item, from, ItemEffects.lob(from, to, definition))


# --- Plans ----------------------------------------------------------------------

## Dos de l'orateur, la salle entiere qui le fixe.
func shot_fright_back() -> void:
	await on_stage()
	frame(Vector3(0.75, 3.0, 4.7), Vector3(-0.1, 2.3, -6.0), 52)
	names(false)
	await action()
	move(Vector3(0.45, 2.95, 4.0), Vector3(-0.1, 2.3, -6.0), 46, 6.0, Tween.TRANS_LINEAR)
	await wait(2.0)
	who(SPEAKER).set_look(0.35, -0.1)
	await wait(1.2)
	who(SPEAKER).set_look(-0.3, 0.0)
	await wait(2.8)


## L'orateur de face, en sueur, l'ecran geant derriere lui.
func shot_fright_face() -> void:
	await on_stage()
	names(false)
	var s := who(SPEAKER)
	frame(Vector3(0.25, 2.75, -0.5), Vector3(0.0, 2.62, 2.4), 34)
	await action()
	move(Vector3(0.1, 2.75, 0.5), Vector3(0.0, 2.7, 2.4), 30, 5.0, Tween.TRANS_LINEAR)
	await wait(1.0)
	s.set_look(0.5, -0.1)
	await wait(0.5)
	s.set_look(-0.45, -0.05)
	await wait(0.6)
	s.set_look(0.0, 0.1)
	await wait(2.9)


## La premiere tomate, vue de cote : ralenti, impact, l'orateur s'effondre.
func shot_splat() -> void:
	await on_stage()
	names(false)
	var head := who(SPEAKER).get_eye_position()
	frame(Vector3(-2.1, 2.7, 0.7), head + Vector3(0.2, -0.05, -0.6), 44)
	await action()
	throw(5, &"tomato")
	await wait(0.13)
	move(Vector3(-1.6, 2.65, 1.0), head + Vector3(0.1, -0.1, -0.25), 38, 0.25, Tween.TRANS_LINEAR)
	Engine.time_scale = 0.1
	while not who(SPEAKER).is_ragdoll():
		await get_tree().process_frame
	print("HIT %d" % Engine.get_process_frames())
	shake = 0.3
	Engine.time_scale = 0.5
	move(Vector3(-2.2, 2.5, -0.4), Vector3(0.1, 1.7, 2.6), 50, 0.7, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	await wait(0.3)
	Engine.time_scale = 1.0
	await wait(2.0)


## La meme, camera accrochee derriere la tomate.
func shot_tomato_cam() -> void:
	await on_stage()
	names(false)
	frame(Vector3(0.6, 2.9, -3.4), who(SPEAKER).get_eye_position(), 50)
	await action()
	throw(5, &"tomato")
	await get_tree().process_frame
	var tomato := room._projectile_root.get_child(-1) as Node3D
	Engine.time_scale = 0.16
	fov = 58
	while is_instance_valid(tomato) and not who(SPEAKER).is_ragdoll():
		var head := who(SPEAKER).get_eye_position()
		var away := (tomato.global_position - head).normalized()
		pos = tomato.global_position + away * 0.75 + Vector3(0.22, 0.16, 0.0)
		look = head + Vector3(0.0, 0.05, 0.0)
		fov = lerpf(fov, 44.0, 0.02)
		await get_tree().process_frame
	print("HIT %d" % Engine.get_process_frames())
	shake = 0.3
	await wait(0.2)


## La foule explose de joie.
func shot_cheer() -> void:
	await on_stage()
	names(false)
	who(SPEAKER).hide()
	for id in ids():
		if id != SPEAKER:
			clip(who(id), [&"Dance", &"Jump", &"Punch_Jab"][id % 3], 1.2, id * 0.13)
	frame(Vector3(-2.6, 2.6, 1.2), Vector3(0.8, 2.1, -7.0), 58)
	await action()
	move(Vector3(2.2, 2.9, 1.4), Vector3(-0.6, 2.2, -7.0), 52, 4.0)
	for i in 10:
		room._crowd.cheer(90)
		await wait(0.4)


## Toute la salle lance tout, sur tout le monde.
func shot_foodfight() -> void:
	await on_stage(false, 5)
	names(false)
	var items: Array[StringName] = [&"tomato", &"banana", &"tomato", &"paper_ball", &"tomato", &"rose"]
	frame(Vector3(-3.4, 1.9, 4.4), Vector3(0.0, 1.9, -0.2), 60)
	await action()
	move(Vector3(3.2, 2.5, 4.2), Vector3(0.0, 1.7, -0.6), 54, 5.6)
	for i in 110:
		var to := SPEAKER if i % 3 == 0 else 1 + randi() % 8
		var target := who(to).get_eye_position() + Vector3(randf_range(-0.25, 0.25), randf_range(-0.5, 0.1), randf_range(-0.2, 0.2))
		var definition := Game.throwables.find(items[i % items.size()])
		if i % 2 == 0:  # depuis la salle
			var from: Vector3 = room._crowd.throw_origin(randi() % 120)
			room._fx.spawn_projectile(0, definition, from, ItemEffects.lob(from, target, definition))
		else:
			var from := 1 + randi() % 8
			if from != to and not who(from).is_ragdoll():
				throw(from, definition.id, target)
		if i % 9 == 8:
			shake = 0.1
		await wait(0.05)


## Le bombardement, vu du bord de la scene : tout passe au-dessus de la camera.
func shot_foodfight_front() -> void:
	await on_stage(false, 5)
	names(false)
	for id: int in [4, 5, 6]:
		who(id).hide()
	var items: Array[StringName] = [&"tomato", &"banana", &"tomato", &"paper_ball", &"tomato", &"rose"]
	frame(Vector3(-1.5, 1.9, -1.9), Vector3(0.0, 2.5, 3.0), 62)
	await action()
	move(Vector3(1.6, 2.2, -1.5), Vector3(0.0, 2.3, 3.0), 56, 4.5)
	for i in 100:
		var definition := Game.throwables.find(items[i % items.size()])
		var from := Vector3(randf_range(-2.6, 2.6), randf_range(2.6, 4.2), -6.0)
		var target := Vector3(randf_range(-0.5, 0.5), randf_range(1.6, 2.9), 2.4) if i % 2 else Vector3(randf_range(-3.0, 3.0), randf_range(1.4, 2.8), 6.4)
		room._fx.spawn_projectile(0, definition, from, ItemEffects.lob(from, target, definition))
		if i % 9 == 8:
			shake = 0.12
		await wait(0.045)


## Vue du public : le vrai HUD, on lance une tomate.
func shot_pov_throw() -> void:
	await on_stage(true, 5)
	await wait(0.6)
	var aim := who(SPEAKER).get_eye_position()
	var eye: Vector3 = room._camera.global_position
	room._pitch = atan2(aim.y - eye.y, Vector2(aim.x - eye.x, aim.z - eye.z).length())
	room._walker.yaw = atan2(eye.x - aim.x, eye.z - aim.z)
	await wait(0.3)
	await action()
	for i in 3:
		var definition := Game.throwables.find(&"tomato" if i != 1 else &"banana")
		var from: Vector3 = room._camera.global_transform * room.throw_offset
		room._launch_own(definition, from, ItemEffects.lob(from, aim, definition))
		await wait(0.65)
		for id: int in [3, 5, 7]:
			throw(id, &"tomato")
			await wait(0.1)
	await wait(1.2)


## Sur scene, a la place de l'orateur : tout arrive en pleine figure.
func shot_pov_splat() -> void:
	await on_stage(true, 5, ME)
	await wait(0.3)
	await action()
	await wait(0.5)
	for id: int in [4, 5, 6]:
		throw(id, &"tomato", room._camera.global_position)
		await wait(0.16)
	for i in 8:
		throw(2 + i % 7, &"banana" if i % 2 else &"paper_ball", room._camera.global_position + Vector3(randf_range(-0.6, 0.6), 0.0, 0.0))
		await wait(0.2)
	await wait(0.6)


## Les buzzers tombent un par un, la salle vire au rouge.
func shot_buzz() -> void:
	await on_stage(false, 3)
	names(false)
	frame(Vector3(-3.6, 2.5, 2.9), Vector3(-2.6, 2.0, -1.2), 52)
	await action()
	move(Vector3(3.0, 2.9, 3.4), Vector3(0.8, 2.0, -2.2), 48, 3.6)
	await wait(0.3)
	for id: int in [3, 1, 4, 5, 6, 7, 8]:
		clip(who(id), &"Interact", 1.6, 0.2)
		await wait(0.2)
		Game.debug_buzz(id)
		shake = 0.05
		await wait(0.22)
	await wait(1.6)


## Le blobfish prend forme sur l'ecran geant.
func shot_draw() -> void:
	await on_stage(false, 3, SPEAKER, false)
	names(false)
	var s := who(SPEAKER)
	s.global_position = Vector3(-1.5, 1.0, 3.4)
	s.rotation.y += PI * 0.86
	clip(s, &"Pistol_Aim_Up")
	frame(Vector3(-3.2, 2.3, -1.3), Vector3(0.6, 6.0, 8.3), 58)
	await action()
	move(Vector3(-1.2, 2.6, -0.4), Vector3(0.9, 6.9, 8.3), 50, 4.4)
	for stroke in blobfish():
		var points: PackedVector2Array = stroke[0]
		for i in range(0, points.size(), 3):
			Game.whiteboard_stroke.emit(points.slice(i, i + 4), stroke[1], stroke[2], i == 0)
			await get_tree().process_frame
	await wait(1.6)


## Traits du dessin : [points 0..1, feutre, epaisseur].
func blobfish() -> Array:
	var c := Vector2(0.62, 0.52)
	var arc := func(center: Vector2, radius: Vector2, from: float, to: float, count: int) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in count + 1:
			var a := lerpf(from, to, float(i) / count)
			points.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y) * (1.0 + 0.04 * sin(a * 5.0)))
		return points
	var fill := PackedVector2Array()  # coloriage rose, en zigzag
	for i in 66:
		var y := lerpf(-0.9, 0.9, i / 65.0)
		var side := 1.0 if i % 2 else -1.0
		fill.append(c + Vector2(side * 0.15 * sqrt(1.0 - y * y), y * 0.29))
	return [
		[fill, 6, 26.0],
		[arc.call(c, Vector2(0.17, 0.33), -2.6, 3.9, 80), 0, 12.0],
		[arc.call(c + Vector2(0.2, 0.08), Vector2(0.045, 0.1), -1.9, 1.9, 18), 0, 12.0],
		[arc.call(c + Vector2(-0.2, 0.08), Vector2(0.045, 0.1), 1.3, 5.0, 18), 0, 12.0],
		[arc.call(c + Vector2(-0.07, -0.11), Vector2(0.026, 0.055), 0.0, 6.5, 22), 0, 12.0],
		[arc.call(c + Vector2(0.07, -0.11), Vector2(0.026, 0.055), 0.0, 6.5, 22), 0, 12.0],
		[arc.call(c + Vector2(0.0, 0.03), Vector2(0.045, 0.09), -0.5, 3.7, 24), 0, 12.0],
		[arc.call(c + Vector2(0.0, 0.26), Vector2(0.1, 0.09), 3.5, 5.95, 24), 0, 14.0],
	]


## La roue des evenements, sur la vraie carte d'annonce.
func shot_wheel() -> void:
	round_intro(5)
	room = STAGE.instantiate()
	add_child(room)
	room._move_timer = INF
	await wait(2.0)
	Game._rpc_phase(Game.Phase.TALK_INTRO, 6.0, {"index": 0, "count": 8, "order": ids(),
		"speaker": SPEAKER, "subject": "Blobfish", "image": PackedByteArray()})
	await wait(0.9)
	await action()
	await wait(0.6)
	zoom(room.get_node("UI"), Vector2(690, 765), 2.5, 0.5)
	await wait(3.6)


func _party(event: int) -> void:
	await on_stage(false, event)
	names(false)
	for id in ids():
		clip(who(id), &"Dance", 1.15, id * 0.07)


## Disco Fever : tout le monde danse.
func shot_disco() -> void:
	await _party(20)
	for light: Light3D in room._lights:
		light.light_energy *= 2.2
	frame(Vector3(-3.2, 3.4, -5.4), Vector3(0.0, 2.2, 2.4), 52)
	await action()
	move(Vector3(3.2, 2.6, -4.6), Vector3(0.0, 2.3, 2.4), 48, 5.0, Tween.TRANS_LINEAR)
	for i in 12:
		room._crowd.cheer(30)
		await wait(0.42)


## Blackout : l'orateur seul dans son projecteur.
func shot_blackout() -> void:
	await on_stage(false, 19)
	names(false)
	frame(Vector3(0.0, 6.6, -8.4), Vector3(0.0, 2.8, 2.4), 46)
	await action()
	move(Vector3(0.0, 5.2, -5.2), Vector3(0.0, 2.8, 2.4), 42, 4.0)
	await wait(4.0)


## Upside Down : la camera de l'orateur se retourne.
func shot_upside() -> void:
	await on_stage(false, 14)
	names(false)
	who(SPEAKER).hide()
	frame(Vector3(0.0, 2.75, 2.6), Vector3(0.0, 2.5, -6.0), 64)
	await action()
	await wait(0.3)
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT).tween_property(self, ^"roll", PI, 1.1)
	await wait(3.0)


## Les lettres LARP IT de la scene, plein cadre.
func shot_letters() -> void:
	await on_stage(false, 3)
	names(false)
	who(SPEAKER).hide()
	for id in ids():
		who(id).hide()
	frame(Vector3(-0.5, 1.8, -4.6), Vector3(0.0, 2.1, 6.8), 75)
	await action()
	shake = 0.35
	move(Vector3(0.0, 1.5, -0.1), Vector3(0.0, 2.0, 6.8), 46, 0.35, Tween.TRANS_EXPO, Tween.EASE_OUT)
	await wait(0.35)
	move(Vector3(0.1, 1.5, 0.5), Vector3(0.0, 2.0, 6.8), 44, 4.0, Tween.TRANS_LINEAR)
	await wait(3.5)


## Le vote : la vraie fenetre, les accusations changent.
func shot_vote() -> void:
	await on_stage()
	var talks: Array = []
	for id in ids():
		talks.append({"id": id, "subject": SUBJECTS[id - 1]})
	Game._rpc_phase(Game.Phase.VOTE, 45.0, {"talks": talks, "picks": 3})
	ui(true)
	room._camera.make_current()
	await wait(1.2)
	await action()
	var vote: Control = room._vote_ui
	for step: Array in [[3, 0], [5, 1], [6, 3], [4, 3], [7, 2], [7, 3], [SPEAKER, 3]]:
		Sfx.play("ui_click")
		vote._assign(step[0], step[1])
		vote._refresh()
		await wait(0.42)
	Sfx.play("vote_cast")
	await wait(1.2)


## Roulement de tambour, portrait mystere, puis le larpeur.
func shot_reveal() -> void:
	await on_stage()
	var votes := {1: 2, 3: 2, 4: 6, 5: 6, 6: 2, 7: 4, 8: 6}
	var zero := {}
	var subjects := {}
	for id in ids():
		zero[id] = 0
		subjects[id] = SUBJECTS[id - 1]
	Game._rpc_phase(Game.Phase.RESULTS, LONG, {"results": {"larper": SPEAKER, "theme": "", "subjects": subjects,
		"talk_points": zero.duplicate(), "rank_votes": {}, "suspect_votes": votes, "finders": [1, 3, 6], "survived": true,
		"larper_points": 400, "found_points": 200, "gains": zero.duplicate(), "parts": {}, "multiplier": 1}, "scores": zero})
	ui(true)
	room._camera.make_current()
	await wait(0.4)
	await action()
	room._results_ui._go(1)
	await wait(6.5)


## Toute l'equipe devant les lettres : plan de fin.
func shot_cast() -> void:
	await on_stage(false, 3)
	names(false)
	room.set_process(false)
	for stand: Node3D in room._stands:
		stand.hide()
	var moves: Array[StringName] = [&"Dance", &"Idle_Talking", &"Dance", &"Punch_Jab", &"Dance", &"Spell_Simple_Idle", &"Dance", &"Jump"]
	var spots: Array[Vector2] = [Vector2(3.6, 5.0), Vector2(-3.65, 5.0), Vector2(-4.3, 5.4), Vector2(4.25, 5.4),
		Vector2(-4.9, 5.0), Vector2(4.85, 5.0), Vector2(5.5, 5.4), Vector2(-5.55, 5.4)]
	for i in CAST.size():
		var avatar := who(i + 1)
		avatar.show()
		avatar.mic_shown = i + 1 == SPEAKER
		room._place(avatar, Vector3(spots[i].x, 1.0, spots[i].y), spots[i].x * 0.09, 0.0, 0.0)
		clip(avatar, moves[i], 1.0, i * 0.21)
	frame(Vector3(0.0, 2.0, -3.2), Vector3(0.0, 0.95, 6.5), 46)
	await action()
	move(Vector3(0.0, 1.9, -2.5), Vector3(0.0, 0.95, 6.5), 45, 8.0, Tween.TRANS_LINEAR)
	for i in 24:
		var from: Vector3 = room._crowd.throw_origin(randi() % 60)
		var definition := Game.throwables.find(&"rose" if i % 3 else &"tomato")
		room._fx.spawn_projectile(0, definition, from, ItemEffects.lob(from, Vector3(randf_range(-5.0, 5.0), 1.1, 3.2), definition))
		await wait(0.33)


## L'open space : travelling le long des bureaux.
func shot_office() -> void:
	await in_office()
	names(false)
	frame(Vector3(-4.6, 1.75, 0.2), Vector3(0.0, 0.95, -0.1), 60)
	await action()
	move(Vector3(-2.2, 1.6, 0.05), Vector3(2.5, 0.9, 0.0), 54, 5.0, Tween.TRANS_LINEAR)
	for i in 9:
		Sfx.play_random("key_type", 3, -8.0)
		await wait(0.16)
	await wait(3.4)


## Deux collegues a leur poste, de face.
func shot_office_close() -> void:
	await in_office()
	names(false)
	var a: Avatar = room._station_avatar(0)
	var b: Avatar = room._station_avatar(1)
	var mid := (a.global_position + b.global_position) / 2.0
	frame(mid + Vector3(-1.2, 1.5, -1.6), mid + Vector3(0.0, 1.05, 0.0), 46)
	await action()
	move(mid + Vector3(0.9, 1.45, -1.5), mid + Vector3(0.2, 1.05, 0.0), 42, 4.0, Tween.TRANS_LINEAR)
	for i in 20:
		Sfx.play_random("key_type", 3, -6.0)
		if i == 9:
			a.set_look(-1.1, 0.0)
		await wait(0.19)


## Salle des serveurs : la course vers le routeur.
func shot_server_run() -> void:
	await in_office()
	names(false)
	var server: Node3D = room._room.find_child("ServerRoom", true, false)
	var runner: Avatar = room._station_avatar(0)
	runner.set_typing(false)
	runner.set_pose(&"stand")
	var base := server.global_position
	runner.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), base + Vector3(3.1, 0.0, -2.1))
	clip(runner, &"Sprint", 1.3)
	frame(base + Vector3(1.2, 1.4, -2.0), base + Vector3(3.1, 1.1, -2.1), 64)
	await action()
	create_tween().tween_property(runner, ^"global_position", base + Vector3(-2.4, 0.0, -2.1), 2.0)
	move(base + Vector3(-4.3, 1.2, -2.05), base + Vector3(-1.5, 1.1, -2.1), 66, 2.0, Tween.TRANS_LINEAR)
	handheld = 0.05
	for i in 9:
		Sfx.play("footstep_%d" % (1 + i % 4), -4.0, 1.1)
		await wait(0.2)
	await wait(0.3)


## Le routeur crache son code.
func shot_router() -> void:
	await in_office()
	names(false)
	Game.wifi_codes = {ME: "482915", 2: "117340", 3: "902218"}
	var server: Node3D = room._room.find_child("ServerRoom", true, false)
	var routers: Array = server.routers
	var owners: Array[int] = []
	for i in routers.size():
		owners.append(1 + i % 3)
	Game.wifi_routers = owners
	Game.wifi_changed.emit()
	var router: WifiRouter = routers[0]
	var front := -router.global_basis.z.normalized()
	var at := router.global_position
	frame(at + front * 1.3 + Vector3(0.0, 0.25, 0.35), at + Vector3(0.0, 0.08, 0.0), 40)
	await action()
	move(at + front * 0.55 + Vector3(0.0, 0.12, 0.05), at + Vector3(0.0, 0.08, 0.0), 36, 0.9, Tween.TRANS_EXPO, Tween.EASE_OUT)
	await wait(0.7)
	router.press()
	Sfx.play("ui_startup", -6.0)
	await wait(2.0)


## "You are the larper" : la vraie carte de role.
func shot_brief() -> void:
	brief(true, "Creatures of the deep", "Blobfish")
	round_intro()
	room = OFFICE.instantiate()
	add_child(room)
	await wait(2.2)  # la camera s'assoit
	await action()
	await wait(0.35)
	for layer in room.find_children("*", "CanvasLayer", true, false):
		zoom(layer, Vector2(820, 345), 1.9, 0.35)
	await wait(3.2)


## Console du larpeur : les ecrans des autres, et les hacks qui partent.
func shot_console() -> void:
	var desktop := await at_desk(true)
	var console := desktop._console
	await wait(2.0)
	await action()
	await wait(0.5)
	for step: Array in [[3, &"popup_storm"], [5, &"gravity"], [4, &"jumpscare"], [7, &"maxwell"], [6, &"keygen"]]:
		console._on_target_chosen(step[0])
		await wait(0.22)
		console._on_hack_pressed(Game.hack_def(step[1]))
		await wait(0.42)
	await wait(1.5)


## Trois minutes de recherche : l'article defile, les notes se remplissent.
func shot_research() -> void:
	var desktop := await at_desk()
	var notes := desktop._notepad_window.get_node("%Notes") as TextEdit
	var text := notes.text + "- lives alone. relatable\n- zero natural skills\n- is basically me\n"
	notes.text = ""
	await action()
	create_tween().set_trans(Tween.TRANS_SINE).tween_property(desktop.browser.scroll, ^"scroll_vertical", 700, 3.5)
	for i in text.length():
		notes.text += text[i]
		if i % 4 == 0:
			Sfx.play_random("key_type", 3, -8.0)
		if i % 2 == 0:
			await get_tree().process_frame
	await wait(1.5)


## Un hack (hack_ID) qui tombe sur le PC en pleine recherche.
func film_hack(id: StringName) -> void:
	await at_desk()
	await action()
	await wait(0.25)
	Game.hack_received.emit(id, Args.get_int("seed", 3))
	await wait(5.0)
