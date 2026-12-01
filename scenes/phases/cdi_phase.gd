extends Node3D
## Ecran du CDI (un open space de bureau) : salle d'attente (LOBBY), annonce de la manche
## (INTRO) et recherches sur les PC (RESEARCH).
##
## La salle (res://scenes/world/cdi_room.tscn) contient 8 postes. Chaque joueur recoit
## un poste selon son rang d'arrivee (Net.player_slot). Les avatars sont deja poses sur
## les postes dans la scene : on les affiche, on les colore, ou on les cache.
##
## On s'y promene a la premiere personne (noeud Walker, comme dans la salle de conference) :
##   - au LOBBY, la camera reste fixe (noeud LobbyCamera) : on ne marche pas ;
##   - en RESEARCH, chacun demarre assis devant son bureau (plein ecran). "Se lever" dans le
##     menu Demarrer le fait marcher dans la salle ; C pres de son poste le rassoit.
## Les ecrans des laptops ne montrent jamais le contenu d'un autre joueur : en RESEARCH,
## ceux des autres affichent un filtre de confidentialite sombre, et le sien une capture
## de son propre bureau prise sur sa machine (rien ne passe par le reseau).
## La position de chacun part par Game.send_move ; les avatars des autres suivent.

## Duree du travelling de la vue d'ensemble vers le poste du joueur, en secondes.
@export var camera_move_time: float = 1.8
## Radians de rotation par pixel de souris (multiplie par le reglage du joueur).
@export var mouse_sensitivity: float = 0.0025
## Angle maximal vers le haut et vers le bas, en degres.
@export var pitch_limit: float = 75.0
## Distance a son poste (au fauteuil) en dessous de laquelle on peut s'y rasseoir, en metres.
@export var sit_distance: float = 1.4
## Recul du point ou l'on apparait debout, derriere le fauteuil de son poste, en metres.
@export var stand_offset: float = 0.75
## Vivacite avec laquelle les avatars des autres rattrapent leur position recue.
@export var remote_smoothing: float = 14.0
## Distance parcourue entre deux bruits de pas du joueur, en metres.
@export var step_length: float = 1.5
## Volume des bruits de pas, en dB.
@export var step_volume_db: float = -16.0
## Couleur des ecrans des autres joueurs pendant la recherche (filtre de confidentialite).
@export var privacy_color: Color = Color(0.03, 0.03, 0.05)
## Distance (depuis les yeux) a laquelle on attrape un objet (E) ou clique sur l'enceinte, en metres.
@export var pick_reach: float = 2.4
## Distance de l'objet tenu en main devant les yeux, en metres (plus sa demi-taille).
@export var hold_distance: float = 0.55
## Vitesse d'un objet lance (clic), en metres par seconde.
@export var throw_speed: float = 9.0

const MOVE_SEND_INTERVAL := 0.08
const THROW_ICON := preload("res://assets/icons/lucide/send.svg")
const MUSIC_ICON := preload("res://assets/icons/lucide/volume-2.svg")
const OS_THEME := preload("res://assets/ui/os_theme.tres")

## Le joueur local marche (corps Walker actif) au lieu d'etre assis a son poste.
var _walking := false
var _pitch := 0.0
var _step_distance := 0.0
var _move_timer := 0.0
var _last_sent_move: Array = []
var _camera_tween: Tween
## id du joueur -> derniere position recue { "position", "yaw", "pitch", "seated" }.
var _remote: Dictionary = {}
## id du joueur -> metres marches par son avatar depuis son dernier bruit de pas.
var _remote_steps: Dictionary = {}
## Avatar -> sa place d'origine dans la scene (Transform3D local), assis a son poste.
var _home: Dictionary = {}
## Avatar -> vrai tant qu'il se promene hors de son poste.
var _roaming: Dictionary = {}
## Numero de poste -> materiau d'origine de l'ecran de son laptop.
var _screen_materials: Dictionary = {}
var _privacy_material: StandardMaterial3D
## Meubles mobiles par numero (MovableProp.index).
var _props: Array[MovableProp] = []
## Objet tenu en main par le joueur local (null : mains vides), et son orientation par
## rapport au regard (il tourne avec le joueur).
var _held: MovableProp
var _held_basis := Basis.IDENTITY
## Petite fenetre de l'enceinte : choisir un MP3, ou la couper.
var _link_dialog := PanelContainer.new()
var _link_stop := Button.new()
var _mp3_button := Button.new()
var _mp3_picker := FileDialog.new()

@onready var _room: CdiRoom = %Room
@onready var _camera: Camera3D = %Camera
@onready var _walker: Walker = %Walker
@onready var _lobby_ui: Control = %LobbyUI
@onready var _intro: Control = %IntroCard
@onready var _desktop: Desktop = %Desktop
@onready var _walk_hud: Control = %WalkHud
@onready var _sit_pill: Control = %SitPill
@onready var _grab_pill: Control = %GrabPill
@onready var _use_pill: Control = %UsePill
@onready var _use_icon: TextureRect = %UseIcon
@onready var _round_label: Label = %RoundLabel
@onready var _role_label: Label = %RoleLabel
@onready var _theme_label: Label = %ThemeLabel
@onready var _subject_label: Label = %SubjectLabel
## Champ du sujet a ecrire (phase WRITE), ajoute sous les textes de la carte d'annonce.
var _topic_input := LineEdit.new()
var _pc_call := Label.new()


func _ready() -> void:
	Net.players_changed.connect(_refresh_avatars)
	Game.phase_changed.connect(_apply_phase)
	Game.brief_changed.connect(_fill_intro)
	Game.player_moved.connect(_on_player_moved)
	_desktop.stand_up_requested.connect(_stand_up)
	_topic_input.max_length = Game.MAX_TOPIC_LENGTH
	_topic_input.placeholder_text = "Press Enter to send"
	_topic_input.custom_minimum_size = Vector2(600, 56)
	_topic_input.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_topic_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_topic_input.visible = false
	_topic_input.text_submitted.connect(_send_topic)
	_subject_label.add_sibling(_topic_input)
	# Larpeur debout quand son PC se libere : ses secondes ne partent qu'une fois assis.
	_pc_call.text = "Your PC is free: sit down to research your subject!"
	_pc_call.theme_type_variation = &"HudTitle"
	_pc_call.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pc_call.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE, 120)
	_pc_call.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pc_call.visible = false
	_walk_hud.add_sibling(_pc_call)
	# Numero de chaque meuble mobile (rendus mobiles par la salle), le meme chez tous : ordre de l'arbre.
	for prop: MovableProp in get_tree().get_nodes_in_group(&"movable_props"):
		prop.index = _props.size()
		_props.append(prop)
	Game.prop_moved.connect(func(index: int, place: Transform3D) -> void:
		if index < _props.size() and is_instance_valid(_props[index]):
			_props[index].follow(place))
	Game.speaker_stopped.connect(_room.stop_music)
	Game.speaker_mp3_received.connect(_room.set_music_mp3)
	_build_link_dialog()
	(%MoveKeysLabel as Label).text = TalkHud.move_keys_label()
	for slot in Net.MAX_PLAYERS:
		var avatar := _station_avatar(slot)
		if avatar != null:
			_home[avatar] = avatar.transform
		var screen := _station_screen(slot)
		if screen != null:
			_screen_materials[slot] = screen.material_override
	_privacy_material = StandardMaterial3D.new()
	_privacy_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_privacy_material.albedo_color = privacy_color
	# Le navigateur cache demarre des la salle d'attente : il sera pret pour la recherche.
	if DisplayServer.get_name() != "headless":
		HiddenBrowser.start()
	_place_camera(_overview_transform())
	_apply_phase(Game.phase)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _apply_phase(phase: Game.Phase) -> void:
	_lobby_ui.visible = phase == Game.Phase.LOBBY
	_intro.visible = phase == Game.Phase.INTRO  # WRITE : la carte arrive une fois assis (_fill_write)
	_topic_input.visible = phase == Game.Phase.WRITE
	# Chaque phase commence avec tout le monde a son poste.
	_remote.clear()
	_last_sent_move = []
	for avatar: Avatar in _home:
		_send_home(avatar)
	_set_walking(false)
	_refresh_screens()
	match phase:
		Game.Phase.LOBBY:
			# Salle d'attente : vue fixe de la salle, la fenetre du lobby a droite.
			_place_camera(_lobby_transform())
		Game.Phase.WRITE:
			_move_camera(_seat_camera_transform())
			_fill_write()
		Game.Phase.INTRO:
			_fill_intro()
			_move_camera(_seat_camera_transform())
		Game.Phase.RESEARCH:
			_place_camera(_seat_camera_transform())
			_desktop.start_session()
	_refresh_avatars()


func _fill_write() -> void:
	_round_label.text = tr("ROUND %d / %d") % [Game.round_index + 1, Game.rounds_total]
	_role_label.text = tr("Write a topic")
	_theme_label.text = tr("Someone else will have to present it")
	_subject_label.visible = false
	_topic_input.clear()
	_topic_input.editable = true
	get_tree().create_timer(Game.SEAT_TIME).timeout.connect(func() -> void:
		if Game.phase == Game.Phase.WRITE:
			_intro.visible = true
			_topic_input.grab_focus())


func _send_topic(text: String) -> void:
	if text.strip_edges().is_empty() or Game.topic_sent:
		return
	Game.submit_topic(text)
	_topic_input.editable = false
	_theme_label.text = tr("Waiting for the others...")
	Sfx.play("ui_click")


func _fill_intro() -> void:
	if Game.phase == Game.Phase.WRITE:
		return  # le brief arrive juste avant INTRO : on ne cache pas encore le champ
	_round_label.text = tr("ROUND %d / %d") % [Game.round_index + 1, Game.rounds_total]
	# Le moins de texte possible : le theme en gros, le sujet en dessous.
	if Game.is_larper:
		_role_label.text = tr("YOU ARE THE LARPER")
		_theme_label.text = "%s — %s" % [tr("Sabotage the others"), Game.theme]
		_subject_label.text = Game.subject
	else:
		_role_label.text = Game.theme
		_theme_label.text = tr("Your topic")
		_subject_label.text = Game.subject
	_subject_label.visible = not _subject_label.text.is_empty()


# --- Marcher, s'asseoir ----------------------------------------------------------

## Passe le joueur local debout (corps actif, a cote de son poste) ou assis a son poste.
func _set_walking(walking: bool) -> void:
	_walking = walking
	var researching := Game.phase == Game.Phase.RESEARCH
	# Assis en recherche, le bureau couvre tout l'ecran : inutile de dessiner la salle.
	_desktop.visible = researching and not walking
	_room.visible = walking or not researching
	_walk_hud.visible = walking
	if not walking:
		_drop(Vector3.ZERO)
		_link_dialog.hide()
		_walker.set_active(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	var station := _station(Net.player_slot(Net.local_id()))
	var station_basis := station.global_basis if station != null else Basis()
	var feet := (station.global_position if station != null else Vector3.ZERO) + station_basis.z * stand_offset
	_pitch = -0.15
	_walker.set_active(true, feet, station_basis.get_euler().y)
	# Debout tout de suite, pour que la camera parte de ses yeux et non du siege.
	var own := _avatar_of(Net.local_id())
	if own != null:
		_place(own, _walker.global_position, _walker.yaw, _pitch, 0.0)
	_place_camera(_walking_camera())


## "Se lever" du menu Demarrer : l'ecran de son laptop garde une image de son bureau.
func _stand_up() -> void:
	if _walking or Game.phase != Game.Phase.RESEARCH:
		return
	# Sans rendu (bots headless), frame_post_draw ne vient jamais (et il n'y a rien a capturer).
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw  # le menu Demarrer vient de se fermer
	if _walking:
		return  # deja leve entre-temps
	var shot := _desktop.capture_screen()
	if shot != null:
		shot.resize(640, maxi(640 * shot.get_height() / shot.get_width(), 1), Image.INTERPOLATE_BILINEAR)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = ImageTexture.create_from_image(shot)
		var screen := _station_screen(Net.player_slot(Net.local_id()))
		if screen != null:
			screen.material_override = material
	_set_walking(true)
	Input.mouse_mode = _grab_mode()
	_refresh_avatars()


func _can_sit() -> bool:
	if not _walking or Game.phase != Game.Phase.RESEARCH:
		return false
	var station := _station(Net.player_slot(Net.local_id()))
	return station != null and _walker.global_position.distance_to(station.global_position) <= sit_distance


func _sit_down() -> void:
	_set_walking(false)
	var avatar := _avatar_of(Net.local_id())
	if avatar != null:
		_send_home(avatar)
	_place_camera(_seat_camera_transform())
	_refresh_avatars()


func _grab_mode() -> Input.MouseMode:
	return Input.MOUSE_MODE_CAPTURED


## Le regard a la souris passe avant tout le reste (_input et non _unhandled_input).
func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or not _walking:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var turn := motion.relative * mouse_sensitivity * Profile.mouse_sensitivity
	_pitch = clampf(_pitch - turn.y, -deg_to_rad(pitch_limit), deg_to_rad(pitch_limit))
	_walker.yaw = wrapf(_walker.yaw - turn.x, -PI, PI)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _walking:
		return
	if _link_dialog.visible:
		if event.is_action_pressed(&"toggle_mouse"):
			_close_link_dialog()
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# Sans capture de souris (--no-grab, bots), les clics servent directement.
	var in_control := captured or _grab_mode() != Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed(&"toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else _grab_mode()
	elif event is InputEventMouseButton and event.pressed and not in_control and event.button_index < MOUSE_BUTTON_WHEEL_UP:
		# Clic dans la salle (pas sur une fenetre, qui l'aurait garde) : on reprend la souris. Pas la molette :
		# en bout de liste (parametres) elle remonte jusqu'ici et refermait le menu.
		Input.mouse_mode = _grab_mode()
	elif event.is_action_pressed(&"talk_sit") and _can_sit():
		_sit_down()
	elif event.is_action_pressed(&"interact"):
		if _held != null:
			_drop(_walker.velocity)
		else:
			_grab(_aimed_prop())
	elif event.is_action_pressed(&"talk_throw") and in_control:
		if _held != null:
			_drop(_walker.velocity - _camera.global_basis.z * throw_speed)
			Sfx.play("throw_whoosh", -6.0)
		elif _speaker_usable() and _aimed_prop() == _room.speaker:
			_open_link_dialog()


func _process(delta: float) -> void:
	_camera.fov = Profile.field_of_view - 10.0  # le CDI garde ses 10 deg de moins que la scene (60 contre 70)
	_pc_call.visible = _walking and Game.is_larper and Game.larper_unlocked and Game.larper_pc_end < 0.0
	if not _walking:
		return
	# Un champ de texte a le clavier (lobby, reglages) : les lettres ne font pas marcher.
	var typing := get_viewport().gui_get_focus_owner() is LineEdit or _link_dialog.visible
	var mouse_free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if mouse_free and not typing and _walker.wants_to_move() and DisplayServer.window_is_focused():
		Input.mouse_mode = _grab_mode()
	_walker.controls_enabled = not typing and (not mouse_free or _grab_mode() != Input.MOUSE_MODE_CAPTURED)
	# Son avatar suit son corps, et la camera suit sa tete.
	var own := _avatar_of(Net.local_id())
	if own != null:
		_place(own, _walker.global_position, _walker.yaw, _pitch, _walker.get_walk_amount())
	if _camera_tween == null or not _camera_tween.is_running():
		_camera.global_transform = _walking_camera()
	_carry()
	_sit_pill.visible = _can_sit()
	var aimed := _aimed_prop() if _held == null else null
	_grab_pill.visible = _held != null or (aimed != null and aimed.pickable)
	_use_pill.visible = _held != null or (aimed != null and aimed == _room.speaker and _speaker_usable())
	_use_icon.texture = THROW_ICON if _held != null else MUSIC_ICON
	_play_steps(delta)
	_update_remote_avatars(delta)
	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = MOVE_SEND_INTERVAL
		_send_move()


func _physics_process(delta: float) -> void:
	# Assis, on ne marche pas mais on voit quand meme les autres se promener.
	if not _walking:
		_update_remote_avatars(delta)
		_move_timer -= delta
		if _move_timer <= 0.0 and Game.phase == Game.Phase.RESEARCH:
			_move_timer = MOVE_SEND_INTERVAL
			_send_move()


func _play_steps(delta: float) -> void:
	if not _walker.is_on_floor():
		return
	_step_distance += Vector2(_walker.velocity.x, _walker.velocity.z).length() * delta
	if _step_distance >= step_length:
		_step_distance = 0.0
		Sfx.play_random("footstep", 4, step_volume_db)


## Envoie la position du joueur local, seulement quand elle a change.
func _send_move() -> void:
	var feet: Vector3 = _walker.global_position if _walking else Vector3.ZERO
	var yaw: float = _walker.yaw if _walking else 0.0
	var move := [feet.snappedf(0.01), snappedf(yaw, 0.005), snappedf(_pitch, 0.005), not _walking]
	if move == _last_sent_move:
		return
	_last_sent_move = move
	Game.send_move(feet, yaw, _pitch, not _walking)


# --- Avatars -------------------------------------------------------------------

func _refresh_avatars() -> void:
	var by_slot := {}
	for id in Net.player_ids():
		by_slot[Net.player_slot(id)] = id
	var first_person := Game.phase != Game.Phase.LOBBY or _walking
	for slot in Net.MAX_PLAYERS:
		var avatar := _station_avatar(slot)
		if avatar == null:
			continue
		var id: int = by_slot.get(slot, 0)
		avatar.player_id = id
		# Le joueur local qui marche garde son avatar (sans tete en vue premiere personne).
		avatar.visible = id != 0
		if id == 0:
			continue
		avatar.player_color = Net.player_color(id)
		avatar.display_name = Net.player_name(id)
		avatar.set_hat(StringName(Net.player_hat(id)))
		avatar.emoji = Net.player_emoji(id)
		avatar.set_typing(Game.phase == Game.Phase.RESEARCH and not bool(_roaming.get(avatar, false)))
		avatar.set_body_visible(not (first_person and id == Net.local_id()))


func _station(slot: int) -> Node3D:
	return _room.get_node_or_null("Stations/Station%d" % slot) as Node3D


func _station_avatar(slot: int) -> Avatar:
	return _room.get_node_or_null("Stations/Station%d/Avatar" % slot) as Avatar


func _station_screen(slot: int) -> MeshInstance3D:
	return _room.get_node_or_null("Stations/Station%d/ScreenMesh" % slot) as MeshInstance3D


## Ecrans des laptops : en recherche, ceux des autres passent au filtre de confidentialite.
## Hors recherche, tout le monde a le fond d'ecran d'origine (il n'y a rien a cacher).
func _refresh_screens() -> void:
	var own := Net.player_slot(Net.local_id())
	for slot: int in _screen_materials:
		var screen := _station_screen(slot)
		var hidden := Game.phase == Game.Phase.RESEARCH and slot != own
		screen.material_override = _privacy_material if hidden else _screen_materials[slot]


## Remet un avatar assis a son poste.
func _send_home(avatar: Avatar) -> void:
	_roaming[avatar] = false
	avatar.transform = _home[avatar]
	avatar.set_walking(0.0)
	avatar.set_pose(&"sit")
	avatar.set_look(0.0, 0.0)
	avatar.set_typing(Game.phase == Game.Phase.RESEARCH)


## Pose un avatar debout a un endroit de la salle, tourne vers `yaw`.
func _place(avatar: Avatar, feet: Vector3, yaw: float, pitch: float, walk_amount: float) -> void:
	if not bool(_roaming.get(avatar, false)):
		_roaming[avatar] = true
		avatar.set_typing(false)
		avatar.set_pose(&"stand")
	avatar.global_transform = Transform3D(Basis(Vector3.UP, yaw), feet)
	avatar.set_look(0.0, pitch)
	avatar.set_walking(walk_amount)


func _on_player_moved(player_id: int, feet: Vector3, yaw: float, pitch: float, seated: bool) -> void:
	_remote[player_id] = {"position": feet, "yaw": yaw, "pitch": pitch, "seated": seated}


## Les avatars des autres rattrapent en douceur la derniere position recue.
func _update_remote_avatars(delta: float) -> void:
	var weight := 1.0 - exp(-remote_smoothing * delta)
	for id: int in _remote:
		if id == Net.local_id() or not Net.players.has(id):
			continue
		var avatar := _station_avatar(Net.player_slot(id))
		if avatar == null:
			continue
		var state: Dictionary = _remote[id]
		if bool(state["seated"]):
			if bool(_roaming.get(avatar, false)):
				_send_home(avatar)
			continue
		var target: Vector3 = state["position"]
		if not bool(_roaming.get(avatar, false)):
			# Il vient de se lever : il apparait directement la ou il est.
			_place(avatar, target, float(state["yaw"]), float(state["pitch"]), 0.0)
			continue
		var before := avatar.global_position
		var feet := before.lerp(target, weight)
		var yaw := lerp_angle(avatar.global_rotation.y, float(state["yaw"]), weight)
		var speed := Vector2(feet.x - before.x, feet.z - before.z).length() / maxf(delta, 0.0001)
		_place(avatar, feet, yaw, float(state["pitch"]), clampf(speed / _walker.walk_speed, 0.0, 1.0))
		_remote_steps[id] = float(_remote_steps.get(id, 0.0)) + speed * delta
		if _remote_steps[id] >= step_length:
			_remote_steps[id] = 0.0
			Sfx.play_at("footstep_%d" % randi_range(1, 4), feet, step_volume_db + 6.0, randf_range(0.95, 1.05))


# --- Camera --------------------------------------------------------------------

func _overview_transform() -> Transform3D:
	var overview := _room.get_node_or_null("OverviewCamera") as Node3D
	return overview.global_transform if overview != null else _camera.global_transform


## Vue fixe de la salle d'attente, la fenetre du lobby a droite (noeud LobbyCamera).
func _lobby_transform() -> Transform3D:
	var lobby := _room.get_node_or_null("LobbyCamera") as Node3D
	return lobby.global_transform if lobby != null else _overview_transform()


## Vue assise : l'orientation du CameraPoint du poste (cadrage du laptop), depuis les yeux
## de son avatar assis.
func _seat_camera_transform() -> Transform3D:
	var point := _room.get_node_or_null("Stations/Station%d/CameraPoint" % Net.player_slot(Net.local_id())) as Node3D
	if point == null:
		return _overview_transform()
	return Transform3D(point.global_basis, _eye_position(point.global_position))


## Camera aux yeux du corps qui marche, tournee selon le regard. Balancement reduit
## (Parametres) : les yeux fixes du corps, sans suivre la tete animee.
func _walking_camera() -> Transform3D:
	var eyes := _walker.get_eye_position() if Profile.reduced_bobbing else _eye_position(_walker.get_eye_position())
	return Transform3D(Basis(Vector3.UP, _walker.yaw) * Basis(Vector3.RIGHT, _pitch), eyes)


## Yeux de l'avatar du joueur local : la camera suit sa tete animee. `fallback` sans avatar.
func _eye_position(fallback: Vector3) -> Vector3:
	var own := _avatar_of(Net.local_id())
	return own.get_eye_position() if own != null else fallback


func _place_camera(target: Transform3D) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera.global_transform = target


func _move_camera(target: Transform3D) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "global_transform", target, camera_move_time)


# --- Objets a prendre et a lancer -------------------------------------------------

## Objet mobile vise au centre de l'ecran, a portee de main (null si rien, ou un mur devant).
func _aimed_prop() -> MovableProp:
	var from := _camera.global_position
	var skip: Array[RID] = [_walker.get_rid()]
	if _held != null:
		skip.append(_held.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, from - _camera.global_basis.z * pick_reach,
			1 | MovableProp.LAYER, skip)
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") as MovableProp


func _grab(prop: MovableProp) -> void:
	if prop == null or not prop.pickable:
		return
	_held = prop
	_held_basis = Basis(Vector3.UP, _walker.yaw).inverse() * prop.global_basis.orthonormalized()
	prop.add_collision_exception_with(_walker)
	_carry()
	Sfx.play("ui_click", -8.0)


## L'objet tenu suit le regard, a bout de bras (plus loin s'il est gros).
func _carry() -> void:
	if _held == null:
		return
	if not is_instance_valid(_held):
		_held = null
		return
	var reach := hold_distance + _held_radius(_held)
	var spot := _camera.global_position - _camera.global_basis.z * reach + Vector3.DOWN * 0.15
	_held.hold(Transform3D(Basis(Vector3.UP, _walker.yaw) * _held_basis, spot))


## Lache l'objet tenu a la vitesse `velocity` (un lancer s'il va vite).
func _drop(velocity: Vector3) -> void:
	if _held == null:
		return
	if is_instance_valid(_held):
		_held.release(velocity)
		var prop := _held
		# Le temps qu'il s'eloigne avant que le corps du joueur ne bute dessus.
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if is_instance_valid(prop) and is_instance_valid(_walker):
				prop.remove_collision_exception_with(_walker))
	_held = null


# --- Enceinte : un MP3 joue chez tout le monde (salon prive) ----------------------

func _build_link_dialog() -> void:
	_link_dialog.theme = OS_THEME
	_link_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_link_dialog.custom_minimum_size = Vector2(620, 0)
	_link_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_link_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_link_dialog.add_child(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	_link_stop.text = "Stop"
	_link_stop.pressed.connect(_stop_speaker)
	row.add_child(_link_stop)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(_close_link_dialog)
	row.add_child(cancel)
	_mp3_button.text = tr("Choose an MP3 (%d MB max)") % roundi(Game.MAX_MP3_BYTES / 1_000_000.0)
	_mp3_button.theme_type_variation = &"PrimaryButton"
	_mp3_button.pressed.connect(_mp3_picker.popup_centered)
	row.add_child(_mp3_button)
	_mp3_picker.use_native_dialog = true
	_mp3_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_mp3_picker.access = FileDialog.ACCESS_FILESYSTEM
	_mp3_picker.filters = PackedStringArray(["*.mp3 ; MP3"])
	_mp3_picker.file_selected.connect(_play_mp3_file)
	_link_dialog.add_child(_mp3_picker)
	_link_dialog.hide()
	$UI.add_child(_link_dialog)


func _open_link_dialog() -> void:
	_link_stop.visible = _room.is_music_on()
	_link_dialog.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("ui_click")


func _close_link_dialog() -> void:
	_link_dialog.hide()
	Input.mouse_mode = _grab_mode()


## L'enceinte sert seulement dans un salon prive (entre amis) : pas de son d'inconnus.
func _speaker_usable() -> bool:
	return _room.speaker != null and not Game.is_lobby_public()


## Fichier choisi (salon prive) : il joue ici tout de suite, chez les autres une fois recu.
func _play_mp3_file(path: String) -> void:
	var data := FileAccess.get_file_as_bytes(path)
	var stream := Game.mp3_stream(data)
	if stream == null:
		Sfx.play("ui_error")  # pas un MP3, ou trop gros
		return
	_room.set_music_mp3(stream)
	Game.send_speaker_mp3(data)
	Sfx.play("ui_click")
	_close_link_dialog()


## Coupe l'enceinte, ici et chez les autres.
func _stop_speaker() -> void:
	_room.stop_music()
	Game.send_speaker_stop()
	Sfx.play("ui_click")
	_close_link_dialog()


## Demi-taille de l'objet (sa boite de collision).
static func _held_radius(prop: MovableProp) -> float:
	for child in prop.get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			return (shape.shape as BoxShape3D).size.length() / 2.0
	return 0.2


func _avatar_of(id: int) -> Avatar:
	return _station_avatar(Net.player_slot(id)) if Net.players.has(id) else null
