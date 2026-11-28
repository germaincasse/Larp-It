extends Node3D
## Ecran de la conference : exposes (TALK_INTRO, TALK), vote, resultats, classement final.
##
## La scene (res://scenes/world/ted_stage.tscn) contient 8 sieges de public avec leur
## avatar, et un `SpeakerAvatar` sur scene qui prend l'apparence de l'orateur. Aucun
## avatar n'est cree en jeu : ce sont ces noeuds-la qu'on habille et qu'on deplace.
##
## Pendant un expose, tout le monde joue a la premiere personne, souris capturee :
##   - l'orateur demarre sur scene, micro en main. En visant l'ecran geant et en
##     maintenant le clic, il dessine dessus (les traits partent par Game.send_stroke).
##   - le public demarre assis et voit la scene habillee comme un direct. Il peut lancer
##     des objets sur l'orateur (clic, touches 1 a 4 pour choisir : voir ThrowableDef).
##   - tout le monde peut se lever et marcher dans la salle ou sur la scene (noeud
##     Walker), et sortir son telephone (Tab ou clic droit) pour relire ses notes.
## La position de chacun part par Game.send_move ; les avatars des autres suivent.

enum View { OVERVIEW, PLAY }

## Radians de rotation par pixel de souris (multiplie par le reglage du joueur).
@export var mouse_sensitivity: float = 0.0025
## Angle maximal de rotation de la tete d'un spectateur assis, de chaque cote, en degres.
@export var seat_yaw_limit: float = 115.0
## Angle maximal vers le haut et vers le bas, en degres.
@export var pitch_limit: float = 75.0
## Epaisseur du feutre sur l'ecran geant, en pixels de l'ecran.
@export var marker_width: float = 8.0
## Duree du mouvement de camera entre deux points de vue, en secondes.
@export var camera_move_time: float = 0.9

@export_group("Deplacement")
## Distance a son siege en dessous de laquelle un spectateur peut se rasseoir, en metres.
@export var sit_distance: float = 1.5
## Vivacite avec laquelle les avatars des autres rattrapent leur position recue. Plus
## c'est grand, plus ils collent au reseau (et saccadent s'il est mauvais).
@export var remote_smoothing: float = 14.0

@export_group("Lancers")
## Scene d'un objet en vol (res://scenes/talk/projectile.tscn).
@export var projectile_scene: PackedScene
## Delai entre deux lancers du joueur, en secondes.
@export var throw_cooldown: float = 0.45
## Point de depart d'un lancer par rapport a la camera : a droite, un peu bas, devant.
@export var throw_offset: Vector3 = Vector3(0.25, -0.2, -0.5)
## Volume du "oh" de la salle quand quelqu'un prend une tomate en pleine tete, en dB.
@export var gasp_volume_db: float = -12.0

@export_group("Bruits de pas")
## Distance parcourue entre deux bruits de pas du joueur, en metres.
@export var step_length: float = 1.5
## Volume des bruits de pas, en dB.
@export var step_volume_db: float = -16.0

const MOVE_SEND_INTERVAL := 0.08
const STROKE_SEND_INTERVAL := 0.06

var _view := View.OVERVIEW
## Le joueur local est assis sur son siege (jamais vrai pour l'orateur).
var _seated := false
var _seat: Node3D
var _anchor := Transform3D.IDENTITY
## Assis : angle de la tete par rapport au siege. Debout, c'est Walker.yaw qui compte.
var _yaw := 0.0
var _pitch := 0.0
var _camera_tween: Tween

var _marker_color := 0
var _drawing := false
var _stroke_begins := true
var _pending := PackedVector2Array()
var _last_point := Vector2.INF
var _stroke_timer := 0.0
var _last_sent_pointer := Vector2.INF
var _move_timer := 0.0
var _last_sent_move: Array = []

var _item := 0
var _step_distance := 0.0
var _throw_ready_at := 0
var _projectiles: Array[Projectile] = []

## Objets de l'aile de bureaux (Items) : la boule de bowling vole comme un objet lance.
var _bowling: ThrowableDef
## id du joueur -> { "kind": "down" (a terre) ou "stapled" (agrafe), "until": ms ou -1 }.
var _status: Dictionary = {}
var _staple_presses := 0
var _status_label: Label
var _url_dialog: PanelContainer
var _url_edit: LineEdit
var _speaker_prop: Node3D
var _music_token := 0

## id du joueur -> vrai s'il a son telephone sorti.
var _phones_up: Dictionary = {}
## id du joueur -> derniere position recue { "position", "yaw", "pitch", "seated" }.
var _remote: Dictionary = {}
## Avatar -> sa place d'origine dans la scene (Transform3D local).
var _home: Dictionary = {}
## Avatar -> vrai tant qu'il se promene hors de sa place.
var _roaming: Dictionary = {}

@onready var _stage: Node3D = %Stage
@onready var _camera: Camera3D = %Camera
@onready var _walker: Walker = %Walker
@onready var _projectile_root: Node3D = %Projectiles
@onready var _hud: TalkHud = %TalkHud
@onready var _intro_card: Control = %TalkIntroCard
@onready var _intro_count: Label = %IntroCountLabel
@onready var _intro_name: Label = %IntroNameLabel
@onready var _intro_subject: Label = %IntroSubjectLabel
@onready var _vote_ui: Control = %VoteUI
@onready var _results_ui: Control = %ResultsUI
@onready var _final_ui: Control = %FinalUI
@onready var _leave_button: Button = %LeaveButton
@onready var _phone: Phone = %Phone

@onready var _screen_mesh: MeshInstance3D = _stage.get_node_or_null("BigScreen/ScreenMesh")
@onready var _speaker_avatar: Avatar = _stage.get_node_or_null("SpeakerAvatar")


func _ready() -> void:
	Net.players_changed.connect(_refresh_avatars)
	Game.phase_changed.connect(_apply_phase)
	Game.player_moved.connect(_on_player_moved)
	Game.item_thrown.connect(_on_item_thrown)
	Game.phone_updated.connect(_on_phone_updated)
	_leave_button.pressed.connect(Net.leave)
	Game.item_used.connect(_on_item_used)
	Game.player_status.connect(_on_player_status)
	Game.inventory_changed.connect(_on_inventory_changed)
	_build_item_ui()
	for slot in Net.MAX_PLAYERS:
		var avatar := _seat_avatar(slot)
		if avatar != null:
			_home[avatar] = avatar.transform
	if _speaker_avatar != null:
		_home[_speaker_avatar] = _speaker_avatar.transform
	_camera.global_transform = _overview_transform()
	_apply_phase(Game.phase)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_loop("marker_draw_loop")


# =============================================================================
# Phases
# =============================================================================

func _apply_phase(phase: Game.Phase) -> void:
	_stop_drawing()
	# Chaque expose commence telephones ranges et tout le monde a sa place.
	_phones_up.clear()
	_remote.clear()
	_clear_projectiles()
	for id: int in _status.keys():
		_clear_status(id)
	if Game.phase != Game.Phase.TALK_INTRO and Game.phase != Game.Phase.TALK:
		_stop_music()
	_walker.set_active(false)
	_seated = false
	for avatar: Avatar in _home:
		_send_home(avatar)
	_phone.set_raised(false, false)
	_phone.visible = phase == Game.Phase.TALK
	_intro_card.visible = phase == Game.Phase.TALK_INTRO
	_hud.visible = phase == Game.Phase.TALK
	_vote_ui.visible = phase == Game.Phase.VOTE
	_results_ui.visible = phase == Game.Phase.RESULTS
	_final_ui.visible = phase == Game.Phase.FINAL
	match phase:
		Game.Phase.TALK_INTRO:
			_intro_count.text = tr("TALK %d / %d") % [Game.talk_index + 1, Game.talk_count]
			_intro_name.text = Net.player_name(Game.speaker_id)
			_intro_name.add_theme_color_override("font_color", Net.player_color(Game.speaker_id))
			_intro_subject.text = Game.speaker_subject
			_show_overview()
			Sfx.play("applause", -10.0)
		Game.Phase.TALK:
			_enter_play()
		_:
			_show_overview()
	_refresh_avatars()


func _show_overview() -> void:
	_view = View.OVERVIEW
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_move_camera(_overview_transform(), camera_move_time)


## Debut d'un expose : l'orateur est debout sur scene, le public assis a sa place.
func _enter_play() -> void:
	_view = View.PLAY
	_yaw = 0.0
	_pitch = 0.0
	_last_sent_move = []
	_select_item(0)
	if Game.is_local_speaker():
		_seat = null
		var spot := _stage.get_node_or_null("SpeakerSpot") as Node3D
		var feet := spot.global_position if spot != null else Vector3.ZERO
		_walker.set_active(true, feet, spot.global_rotation.y if spot != null else 0.0)
		_move_camera(_walking_camera(), camera_move_time)
	else:
		_seat = _stage.get_node_or_null("Audience/Seat%d" % Net.player_slot(Net.local_id())) as Node3D
		_seated = _seat != null
		_anchor = _marker_transform("Audience/Seat%d/CameraPoint" % Net.player_slot(Net.local_id()))
		_move_camera(_anchor, camera_move_time)
	Input.mouse_mode = _grab_mode()


func _move_camera(target: Transform3D, duration: float) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "global_transform", target, duration)


func _overview_transform() -> Transform3D:
	return _marker_transform("OverviewCamera")


func _marker_transform(path: String) -> Transform3D:
	var marker := _stage.get_node_or_null(path) as Node3D
	return marker.global_transform if marker != null else _camera.global_transform


## Camera a hauteur d'yeux du corps qui marche, tournee selon le regard.
func _walking_camera() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _walker.yaw) * Basis(Vector3.RIGHT, _pitch), _walker.get_eye_position())


# =============================================================================
# Avatars
# =============================================================================

func _refresh_avatars() -> void:
	var on_stage := Game.phase == Game.Phase.TALK_INTRO or Game.phase == Game.Phase.TALK
	var speaker := Game.speaker_id if on_stage else 0
	var first_person := _view == View.PLAY
	var by_slot := {}
	for id in Net.player_ids():
		by_slot[Net.player_slot(id)] = id
	for slot in Net.MAX_PLAYERS:
		var avatar := _seat_avatar(slot)
		if avatar == null:
			continue
		var occupied: bool = by_slot.has(slot) and by_slot[slot] != speaker
		avatar.visible = occupied
		if occupied:
			_dress(avatar, by_slot[slot])
			avatar.set_body_visible(not (first_person and by_slot[slot] == Net.local_id()))
		avatar.set_phone_visible(occupied and bool(_phones_up.get(by_slot.get(slot, 0), false)))
	if _speaker_avatar != null:
		_speaker_avatar.visible = speaker != 0 and Net.players.has(speaker)
		if _speaker_avatar.visible:
			_dress(_speaker_avatar, speaker)
			_speaker_avatar.mic_shown = true
			_speaker_avatar.set_laser_visible(true)
			_speaker_avatar.set_body_visible(not (first_person and speaker == Net.local_id()))
		_speaker_avatar.set_phone_visible(_speaker_avatar.visible and bool(_phones_up.get(speaker, false)))


func _dress(avatar: Avatar, id: int) -> void:
	avatar.player_color = Net.player_color(id)
	avatar.display_name = Net.player_name(id)
	avatar.set_hat(StringName(Net.player_hat(id)))
	avatar.emoji = Net.player_emoji(id)


func _seat_avatar(slot: int) -> Avatar:
	return _stage.get_node_or_null("Audience/Seat%d/Avatar" % slot) as Avatar


## L'avatar qui represente ce joueur en ce moment (celui de la scene pour l'orateur,
## celui de son siege pour un spectateur).
func _avatar_of(id: int) -> Avatar:
	if not Net.players.has(id):
		return null
	if id == Game.speaker_id and _speaker_avatar != null and _speaker_avatar.visible:
		return _speaker_avatar
	return _seat_avatar(Net.player_slot(id))


## Remet un avatar a sa place dans la scene : assis sur son siege, ou debout sur le rond
## de l'orateur.
func _send_home(avatar: Avatar) -> void:
	_roaming[avatar] = false
	avatar.transform = _home[avatar]
	avatar.set_walking(0.0)
	avatar.set_pose(&"stand" if avatar == _speaker_avatar else &"sit")
	avatar.set_look(0.0, 0.0)


## Pose un avatar debout a un endroit de la salle, tourne vers `yaw`.
func _place(avatar: Avatar, feet: Vector3, yaw: float, pitch: float, walk_amount: float) -> void:
	_roaming[avatar] = true
	if avatar.get_pose() != &"stand":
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
		var avatar := _avatar_of(id)
		if avatar == null or id == Net.local_id():
			continue
		var state: Dictionary = _remote[id]
		if bool(state["seated"]) and avatar != _speaker_avatar:
			if bool(_roaming.get(avatar, false)):
				_send_home(avatar)
			avatar.set_look(float(state["yaw"]), float(state["pitch"]))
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


## L'avatar du joueur local suit son corps : il est invisible pour lui, mais c'est sur
## lui que les objets lances par les autres viennent s'ecraser.
func _update_local_avatar() -> void:
	var avatar := _avatar_of(Net.local_id())
	if avatar == null:
		return
	if _seated:
		avatar.set_look(_yaw, _pitch)
	else:
		_place(avatar, _walker.global_position, _walker.yaw, _pitch, _walker.get_walk_amount())


func _on_phone_updated(player_id: int, raised: bool) -> void:
	_phones_up[player_id] = raised
	var avatar := _avatar_of(player_id)
	if avatar != null:
		avatar.set_phone_visible(raised)


## Sort ou range le telephone du joueur local, et previent les autres.
func _toggle_phone() -> void:
	_phone.toggle()
	_on_phone_updated(Net.local_id(), _phone.raised)
	Game.send_phone(_phone.raised)


# =============================================================================
# Se lever, s'asseoir
# =============================================================================

## Le spectateur quitte son siege : son corps apparait dans le passage, devant le siege.
func _stand_up() -> void:
	if _seat == null or not _seated:
		return
	var stand := _seat.get_node_or_null("StandPoint") as Node3D
	var feet := stand.global_position if stand != null else _seat.global_transform * Vector3(0.0, 0.0, -0.7)
	_walker.set_active(true, feet, _seat.global_rotation.y + _yaw)
	_seated = false


func _can_sit() -> bool:
	if _seat == null or _seated or Game.is_local_speaker():
		return false
	return _walker.global_position.distance_to(_seat.global_position) <= sit_distance


func _sit_down() -> void:
	_walker.set_active(false)
	_seated = true
	_yaw = 0.0
	_pitch = 0.0
	var avatar := _avatar_of(Net.local_id())
	if avatar != null:
		_send_home(avatar)
	_move_camera(_anchor, 0.35)


# =============================================================================
# Entrees
# =============================================================================

## Le regard a la souris passe avant tout le reste (_input et non _unhandled_input) : aucun
## element de l'affichage ne peut avaler le mouvement de la souris.
func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or Game.phase != Game.Phase.TALK or _view != View.PLAY:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var turn := motion.relative * mouse_sensitivity * Profile.mouse_sensitivity
	_pitch = clampf(_pitch - turn.y, -deg_to_rad(pitch_limit), deg_to_rad(pitch_limit))
	if _seated:
		_yaw = clampf(_yaw - turn.x, -deg_to_rad(seat_yaw_limit), deg_to_rad(seat_yaw_limit))
	else:
		_walker.yaw = wrapf(_walker.yaw - turn.x, -PI, PI)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if Game.phase != Game.Phase.TALK:
		return
	if _status_kind(Net.local_id()) == "stapled" and event.is_action_pressed(&"jump"):
		_mash_staple()
		return
	if _status_kind(Net.local_id()) == "down":
		return  # a terre : on ne fait rien d'autre que regarder
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed(&"toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else Input.MOUSE_MODE_CAPTURED
		_stop_drawing()
		return
	if event is InputEventMouseButton and event.pressed and not captured:
		Input.mouse_mode = _grab_mode()
		return
	if event.is_action_pressed(&"talk_phone"):
		_toggle_phone()
		return
	# Telephone sorti : la molette fait defiler les notes.
	if _phone.raised and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_phone.scroll_notes(1)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_phone.scroll_notes(-1)
			return
	var slot := _pressed_slot(event)
	if Game.is_local_speaker():
		if event.is_action_pressed(&"talk_draw"):
			_drawing = true
			_stroke_begins = true
			_last_point = Vector2.INF
			Sfx.play_loop("marker_draw_loop", -12.0)
		elif event.is_action_released(&"talk_draw"):
			_stop_drawing()
		elif event.is_action_pressed(&"talk_clear"):
			Game.whiteboard_cleared.emit()
			Game.clear_whiteboard()
		elif event.is_action_pressed(&"talk_end"):
			Game.end_talk()
		elif slot >= 0 and slot < Whiteboard.MARKER_COLORS.size():
			_marker_color = slot
			_hud.set_marker_color(slot)
	elif event.is_action_pressed(&"talk_throw"):
		if _item >= 4:
			_use_item()
		else:
			_throw()
	elif event.is_action_pressed(&"talk_sit"):
		if _can_sit():
			_sit_down()
	elif slot >= 0:
		_select_item(slot)


## Renvoie 0 a 7 si l'evenement est l'appui sur une des touches 1 a 8, sinon -1.
func _pressed_slot(event: InputEvent) -> int:
	for i in 8:
		if event.is_action_pressed(StringName("slot_%d" % (i + 1))):
			return i
	return -1


func _process(delta: float) -> void:
	# Le bouton pour quitter n'apparait que quand la souris est libre.
	_leave_button.visible = Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	if Game.phase != Game.Phase.TALK or _view != View.PLAY:
		return
	# Souris liberee (Echap, retour sur la fenetre) : des qu'on veut bouger, on la reprend,
	# pour que diriger son personnage aille toujours avec le regard a la souris.
	var mouse_free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if mouse_free and _walker.wants_to_move() and DisplayServer.window_is_focused():
		Input.mouse_mode = _grab_mode()
	var in_control := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _grab_mode() != Input.MOUSE_MODE_CAPTURED
	# A terre, agrafe, ou en train de coller un lien : le corps ne bouge pas.
	in_control = in_control and _status_kind(Net.local_id()).is_empty() and not _url_dialog.visible
	_walker.controls_enabled = in_control
	if _seated and in_control and _walker.wants_to_move():
		_stand_up()
	if _camera_tween == null or not _camera_tween.is_running():
		if _seated:
			_camera.global_transform = Transform3D(
				_anchor.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), _anchor.origin)
		else:
			_camera.global_transform = _walking_camera()
	_update_local_avatar()
	_update_remote_avatars(delta)
	_update_status_effects()
	_play_steps(delta)
	_hud.set_can_sit(_can_sit())
	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = MOVE_SEND_INTERVAL
		_send_move()
		if Game.is_local_speaker():
			_send_pointer()
	if Game.is_local_speaker():
		_update_drawing(delta)


## Bruits de pas du joueur local : un pas tous les `step_length` metres parcourus au sol.
func _play_steps(delta: float) -> void:
	if _seated or not _walker.is_on_floor():
		return
	_step_distance += Vector2(_walker.velocity.x, _walker.velocity.z).length() * delta
	if _step_distance >= step_length:
		_step_distance = 0.0
		Sfx.play_random("footstep", 4, step_volume_db)


## Envoie la position du joueur local, seulement quand elle a change.
func _send_move() -> void:
	var feet: Vector3 = Vector3.ZERO if _seated else _walker.global_position
	var yaw: float = _yaw if _seated else _walker.yaw
	var move := [feet.snappedf(0.01), snappedf(yaw, 0.005), snappedf(_pitch, 0.005), _seated]
	if move == _last_sent_move:
		return
	_last_sent_move = move
	Game.send_move(feet, yaw, _pitch, _seated)


# =============================================================================
# Lancers (public)
# =============================================================================

func _select_item(index: int) -> void:
	# 0 a 3 : objets lancables ; 4 a 7 : objets de l'inventaire (Game.inventory).
	var valid := index < _items().size() if index < 4 else index - 4 < Game.inventory.size()
	if index < 0 or not valid:
		return
	_item = index
	_hud.set_item(index)


## Le joueur local lance l'objet choisi dans la direction qu'il vise.
func _throw() -> void:
	var definition := _chosen_item()
	if definition == null or Time.get_ticks_msec() < _throw_ready_at:
		return
	_throw_ready_at = Time.get_ticks_msec() + int(throw_cooldown * 1000.0)
	var aim := _camera.global_basis
	var direction := (-aim.z).rotated(aim.x, deg_to_rad(definition.loft))
	_launch_own(definition, _camera.global_transform * throw_offset, direction * definition.speed)


## (bots) Lance un objet au hasard sur l'orateur, depuis la place du joueur local.
func throw_at_speaker() -> void:
	if Game.phase != Game.Phase.TALK or Game.is_local_speaker() or _speaker_avatar == null or not _speaker_avatar.visible:
		return
	var items := _items()
	if items.is_empty():
		return
	var definition := items[randi() % items.size()]
	var origin := _camera.global_transform * throw_offset
	var target := _speaker_avatar.get_eye_position() + Vector3(randf_range(-0.6, 0.6), randf_range(-0.9, 0.3), randf_range(-0.6, 0.6))
	_launch_own(definition, origin, _lob(origin, target, definition))


## Objets que le public peut lancer (catalogue de Game).
func _items() -> Array[ThrowableDef]:
	var items: Array[ThrowableDef] = []
	if Game.throwables != null:
		items = Game.throwables.items
	return items


func _chosen_item() -> ThrowableDef:
	var items := _items()
	if Game.is_local_speaker() or _item < 0 or _item >= items.size():
		return null
	return items[_item]


func _launch_own(definition: ThrowableDef, origin: Vector3, velocity: Vector3) -> void:
	_spawn_projectile(Net.local_id(), definition, origin, velocity)
	Game.send_throw(definition.id, origin, velocity)


func _on_item_thrown(player_id: int, item_id: StringName, origin: Vector3, velocity: Vector3) -> void:
	var definition: ThrowableDef = Game.throwables.find(item_id) if Game.throwables != null else null
	if definition != null and Game.phase == Game.Phase.TALK:
		_spawn_projectile(player_id, definition, origin, velocity)


func _spawn_projectile(thrower: int, definition: ThrowableDef, origin: Vector3, velocity: Vector3) -> void:
	if projectile_scene == null:
		return
	var targets: Array[Avatar] = []
	for id in Net.player_ids():
		var avatar := _avatar_of(id)
		if id != thrower and avatar != null and avatar.visible:
			targets.append(avatar)
	var projectile := projectile_scene.instantiate() as Projectile
	_projectile_root.add_child(projectile)
	_projectiles.append(projectile)
	projectile.landed.connect(_on_projectile_landed)
	projectile.tree_exited.connect(func() -> void: _projectiles.erase(projectile))
	projectile.launch(definition, origin, velocity, thrower, targets)


## Un objet vient de toucher quelqu'un ou le decor. Une tomate en pleine tete fait reagir
## la salle ; si c'est la tete du joueur local, son ecran est barbouille un moment.
func _on_projectile_landed(projectile: Projectile, avatar: Avatar, on_head: bool) -> void:
	var definition := projectile.definition
	if definition == _bowling:
		# Renverse par une boule de bowling : chacun annonce sa propre chute.
		if avatar != null and avatar == _avatar_of(Net.local_id()) and _status_kind(Net.local_id()).is_empty():
			Game.report_status("down", Items.BOWLING_STUN)
		if avatar != null:
			Sfx.play("crowd_gasp", gasp_volume_db)
		return
	if avatar == null or definition.splat == null:
		return
	if on_head:
		Sfx.play("crowd_gasp", gasp_volume_db)
	if avatar != _avatar_of(Net.local_id()):
		return
	# La tache collee sur son propre bonhomme se verrait de l'interieur : on la cache au
	# joueur touche (les autres la voient), il a celle de son ecran.
	projectile.hide()
	if on_head and definition.face_splat_time > 0.0:
		_hud.show_face_splat(definition.face_splat_color, definition.face_splat_time)


func _clear_projectiles() -> void:
	for projectile in _projectiles.duplicate():
		if is_instance_valid(projectile):
			projectile.queue_free()
	_projectiles.clear()


## Vitesse de depart qui fait retomber l'objet sur `target` (cloche basse). Si la cible est
## hors de portee, part a 40 degres.
func _lob(from: Vector3, target: Vector3, definition: ThrowableDef) -> Vector3:
	var flat := Vector3(target.x - from.x, 0.0, target.z - from.z)
	var reach := maxf(flat.length(), 0.01)
	var rise := target.y - from.y
	var pull: float = Projectile.GRAVITY * definition.gravity_scale
	var speed: float = definition.speed
	var under_root: float = pow(speed, 4.0) - pull * (pull * reach * reach + 2.0 * rise * speed * speed)
	var angle := atan2(speed * speed - sqrt(under_root), pull * reach) if under_root >= 0.0 else deg_to_rad(40.0)
	return flat.normalized() * cos(angle) * speed + Vector3.UP * sin(angle) * speed


# =============================================================================
# Dessin sur l'ecran geant (orateur)
# =============================================================================

## Point de l'ecran geant vise par le centre de la camera, en coordonnees 0..1.
## Renvoie Vector2.INF si l'orateur ne vise pas l'ecran.
func _aimed_uv() -> Vector2:
	if _screen_mesh == null or _screen_mesh.mesh == null:
		return Vector2.INF
	var to_screen := _screen_mesh.global_transform.affine_inverse()
	var origin := to_screen * _camera.global_position
	var direction := to_screen.basis * (-_camera.global_basis.z)
	if absf(direction.z) < 0.0001:
		return Vector2.INF
	var distance := -origin.z / direction.z
	if distance <= 0.0:
		return Vector2.INF
	var hit := origin + direction * distance
	var bounds := _screen_mesh.mesh.get_aabb()
	var uv := Vector2(
		(hit.x - bounds.position.x) / bounds.size.x,
		1.0 - (hit.y - bounds.position.y) / bounds.size.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return Vector2.INF
	return uv


func _send_pointer() -> void:
	var uv := _aimed_uv()
	if uv.is_equal_approx(_last_sent_pointer):
		return
	_last_sent_pointer = uv
	var on_screen := uv != Vector2.INF
	Game.pointer_updated.emit(uv, on_screen)
	Game.send_pointer(uv if on_screen else Vector2.ZERO, on_screen)


func _update_drawing(delta: float) -> void:
	if not _drawing:
		return
	var uv := _aimed_uv()
	if uv == Vector2.INF:
		# Sortir de l'ecran coupe le trait : le prochain point en commence un nouveau.
		_flush_stroke()
		_stroke_begins = true
		_last_point = Vector2.INF
		return
	if _last_point == Vector2.INF or uv.distance_to(_last_point) > 0.003:
		_pending.append(uv)
		_last_point = uv
	_stroke_timer -= delta
	if _stroke_timer <= 0.0 or _pending.size() >= 32:
		_flush_stroke()


func _flush_stroke() -> void:
	_stroke_timer = STROKE_SEND_INTERVAL
	if _pending.is_empty():
		return
	Game.whiteboard_stroke.emit(_pending, _marker_color, marker_width, _stroke_begins)
	Game.send_stroke(_pending, _marker_color, marker_width, _stroke_begins)
	_stroke_begins = false
	_pending = PackedVector2Array()


func _stop_drawing() -> void:
	if _drawing:
		_flush_stroke()
	_drawing = false
	Sfx.stop_loop("marker_draw_loop")


## Un bot ne capture jamais la souris : sa fenetre est cachee hors de l'ecran et
## piegerait le curseur du joueur. Pareil pour une fenetre de test lancee avec --no-grab.
func _grab_mode() -> Input.MouseMode:
	if Args.has("bot") or Args.has("no-grab"):
		return Input.MOUSE_MODE_VISIBLE
	return Input.MOUSE_MODE_CAPTURED


# =============================================================================
# Objets de l'aile de bureaux (Items) : touches 5 a 8, clic pour utiliser
# =============================================================================

func _build_item_ui() -> void:
	_bowling = ThrowableDef.new()
	_bowling.id = Items.BOWLING_BALL
	_bowling.display_name = Items.display_name(Items.BOWLING_BALL)
	_bowling.model = Items.model(Items.BOWLING_BALL)
	_bowling.speed = 14.0
	_bowling.gravity_scale = 1.0
	_bowling.spin = 0.8
	_bowling.loft = 3.0
	_bowling.hit_sounds = ["thud_soft"]
	_bowling.rolls = true
	var layer := _hud.get_parent()
	_status_label = Label.new()
	_status_label.theme = _hud.theme
	_status_label.theme_type_variation = &"BigWhite"
	_status_label.add_theme_font_size_override("font_size", 44)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.offset_top = 170.0
	_status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_label.hide()
	layer.add_child(_status_label)
	# Petite fenetre pour coller le lien YouTube de l'enceinte.
	_url_dialog = PanelContainer.new()
	_url_dialog.theme = _hud.theme
	_url_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_url_dialog.custom_minimum_size = Vector2(620, 0)
	_url_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_url_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_url_dialog.add_child(box)
	_url_edit = LineEdit.new()
	_url_edit.placeholder_text = "Paste a YouTube link"
	_url_edit.text_submitted.connect(func(_text: String) -> void: _submit_music())
	box.add_child(_url_edit)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(_close_url_dialog)
	row.add_child(cancel)
	var play := Button.new()
	play.text = "Play"
	play.theme_type_variation = &"PrimaryButton"
	play.pressed.connect(_submit_music)
	row.add_child(play)
	_url_dialog.hide()
	layer.add_child(_url_dialog)


## L'objet choisi a disparu de l'inventaire : on revient aux objets lancables.
func _on_inventory_changed() -> void:
	if _item >= 4 and _item - 4 >= Game.inventory.size():
		_select_item(0)


## Clic avec un objet de l'inventaire en main.
func _use_item() -> void:
	var item: StringName = Game.inventory[_item - 4] if _item - 4 < Game.inventory.size() else &""
	match item:
		Items.GOLDEN_GUN, Items.STAPLER:
			var target := _aimed_player(Items.GUN_RANGE if item == Items.GOLDEN_GUN else Items.CLOSE_RANGE)
			if target == 0:
				Sfx.play("ui_error")
				return
			Game.request_use(item, target)
		Items.HELIUM, Items.SF6:
			# Sur le joueur vise, ou sur soi-meme si on ne vise personne.
			Game.request_use(item, _aimed_player(Items.CLOSE_RANGE))
		Items.BOWLING_BALL:
			# Sur quelqu'un : lobee pour tomber juste devant lui, dans l'axe, puis rouler dans ses
			# jambes. Sur personne : droit devant.
			var aim := _camera.global_basis
			var origin := _camera.global_transform * throw_offset
			var velocity := (-aim.z).rotated(aim.x, deg_to_rad(_bowling.loft)) * _bowling.speed
			var target := _aimed_player(Items.GUN_RANGE)
			if target != 0:
				var feet := _avatar_of(target).global_position
				var back := Vector3(origin.x - feet.x, 0.0, origin.z - feet.z).normalized()
				velocity = _lob(origin, feet + back * 1.2, _bowling)
			Game.request_use(item, 0, "%.3f,%.3f,%.3f,%.3f,%.3f,%.3f" % [origin.x, origin.y, origin.z, velocity.x, velocity.y, velocity.z])
		Items.SPEAKER:
			_url_edit.text = ""
			_url_dialog.show()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_url_edit.grab_focus()


func _submit_music() -> void:
	if Items.youtube_id(_url_edit.text).is_empty():
		Sfx.play("ui_error")
		return
	Game.request_use(Items.SPEAKER, 0, _url_edit.text)
	_close_url_dialog()


func _close_url_dialog() -> void:
	_url_dialog.hide()
	_url_edit.release_focus()
	Input.mouse_mode = _grab_mode()


## Le joueur que la camera vise, a moins de `max_range` metres (0 : personne).
func _aimed_player(max_range: float) -> int:
	var from := _camera.global_position
	var to := from - _camera.global_basis.z * max_range
	var best := 0
	var best_distance := INF
	for id in Net.player_ids():
		var avatar := _avatar_of(id)
		if id == Net.local_id() or avatar == null or not avatar.visible:
			continue
		var hit := avatar.hit_by(from, to)
		if hit.is_empty():
			continue
		var distance := from.distance_to(hit["position"])
		if distance < best_distance:
			best = id
			best_distance = distance
	return best


## Effet d'un objet utilise par quelqu'un (l'hote a verifie qu'il l'avait).
func _on_item_used(item: StringName, user_id: int, target_id: int, data: String) -> void:
	if Game.phase != Game.Phase.TALK:
		return
	match item:
		Items.GOLDEN_GUN:
			Sfx.play("breakout_break", 0.0)
			Sfx.play("crowd_gasp", gasp_volume_db)
			_set_status(target_id, "down", Items.GUN_STUN)
		Items.STAPLER:
			Sfx.play("clicker_pop", 0.0)
			_set_status(target_id, "stapled", -1.0)
		Items.HELIUM, Items.SF6:
			var who := target_id if target_id != 0 else user_id
			Voice.set_pitch(who, Items.HELIUM_PITCH if item == Items.HELIUM else Items.SF6_PITCH, Items.GAS_TIME)
			Sfx.play("popup", -6.0)
		Items.BOWLING_BALL:
			var v := data.split(",")
			if v.size() != 6:
				return
			var origin := Vector3(v[0].to_float(), v[1].to_float(), v[2].to_float())
			var velocity := Vector3(v[3].to_float(), v[4].to_float(), v[5].to_float())
			if origin.is_finite() and velocity.is_finite() and origin.length() < Game.MAX_ROAM_DISTANCE:
				_spawn_projectile(user_id, _bowling, origin, velocity.limit_length(Game.MAX_THROW_SPEED))
		Items.SPEAKER:
			_start_music(user_id, data)


func _on_player_status(player_id: int, status: String, seconds: float) -> void:
	if status.is_empty():
		_clear_status(player_id)
	else:
		_set_status(player_id, status, seconds)


func _status_kind(player_id: int) -> String:
	return str(_status.get(player_id, {}).get("kind", ""))


func _set_status(player_id: int, kind: String, seconds: float) -> void:
	if not Net.players.has(player_id):
		return
	_status[player_id] = {"kind": kind, "until": Time.get_ticks_msec() + int(seconds * 1000.0) if seconds > 0.0 else -1}
	if player_id == Net.local_id():
		_staple_presses = 0
		_stop_drawing()
		_refresh_status_label()


func _clear_status(player_id: int) -> void:
	if not _status.has(player_id):
		return
	_status.erase(player_id)
	var avatar := _avatar_of(player_id)
	if avatar != null:
		avatar.rotation.z = 0.0
		if not bool(_roaming.get(avatar, false)):
			_send_home(avatar)
	if player_id == Net.local_id():
		_refresh_status_label()


## Agrafe : Espace a marteler pour se decoller (l'hote previent les autres).
func _mash_staple() -> void:
	_staple_presses += 1
	_refresh_status_label()
	if _staple_presses >= Items.STAPLE_PRESSES:
		Game.report_status("")


func _refresh_status_label() -> void:
	match _status_kind(Net.local_id()):
		"down":
			_status_label.text = tr("Knocked out!")
		"stapled":
			_status_label.text = tr("Stapled! Mash %s to break free (%d)") % [
				OS.get_keycode_string(KEY_SPACE), Items.STAPLE_PRESSES - _staple_presses]
		_:
			_status_label.text = ""
	_status_label.visible = not _status_label.text.is_empty()


## A chaque image : les gens a terre sont couches (et le joueur local voit de travers),
## et les "a terre" se relevent a l'heure.
func _update_status_effects() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _status.keys():
		var entry: Dictionary = _status[id]
		if int(entry["until"]) > 0 and now >= int(entry["until"]):
			_clear_status(id)
			continue
		if entry["kind"] != "down":
			continue
		var avatar := _avatar_of(id)
		if avatar != null:
			avatar.rotation.z = deg_to_rad(80.0)
		if id == Net.local_id() and (_camera_tween == null or not _camera_tween.is_running()):
			_camera.global_transform = Transform3D(
				_camera.global_basis * Basis(Vector3.BACK, deg_to_rad(70.0)), _camera.global_position - Vector3(0, 0.9, 0))


## Enceinte : la musique part chez tout le monde, et l'enceinte apparait a cote de celui
## qui l'a posee. Elle s'arrete au bout de Items.SPEAKER_TIME secondes ou apres les exposes.
func _start_music(user_id: int, video_id: String) -> void:
	_stop_music()
	YoutubePlayer.play(video_id)
	_music_token += 1
	var token := _music_token
	var avatar := _avatar_of(user_id)
	var scene := Items.model(Items.SPEAKER)
	if avatar != null and scene != null:
		_speaker_prop = scene.instantiate() as Node3D
		_stage.add_child(_speaker_prop)
		_speaker_prop.global_position = avatar.global_position + avatar.global_basis * Vector3(0.7, 0.0, 0.0)
		_speaker_prop.scale = Vector3.ONE * 2.2
	# La fenetre du navigateur qui joue la musique prend le premier plan : on le reprend.
	if not Args.has("bot"):
		get_tree().create_timer(1.5).timeout.connect(DisplayServer.window_move_to_foreground)
	await get_tree().create_timer(Items.SPEAKER_TIME).timeout
	if token == _music_token:
		_stop_music()


func _stop_music() -> void:
	_music_token += 1
	YoutubePlayer.stop()
	if is_instance_valid(_speaker_prop):
		_speaker_prop.queue_free()
	_speaker_prop = null
