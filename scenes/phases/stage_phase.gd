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

## Lancers : menu radial, objets en vol.
var _fx: ItemEffects
## Roue des evenements (TalkEvents) sur la carte d'annonce, et ce qu'elle a tire pour la manche.
var _wheel: EventWheel
var _event_label: Label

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
	_build_item_fx()
	_build_wheel()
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
	# Hors de la salle, plus d'effet de la roue : voix normales, son remis.
	AudioServer.set_bus_mute(0, false)
	for id in Net.player_ids():
		Voice.set_effect(id)


# =============================================================================
# Phases
# =============================================================================

func _apply_phase(phase: Game.Phase) -> void:
	_stop_drawing()
	# Chaque expose commence telephones ranges et tout le monde a sa place.
	_phones_up.clear()
	_remote.clear()
	_fx.reset()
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
			_show_intro_name(Game.talk_index > 0 and TalkEvents.id_at(Game.round_event) == TalkEvents.VPN)
			_intro_subject.text = Game.speaker_subject
			_show_overview()
			Sfx.play("applause", -10.0)
			_event_label.text = ""
			# La roue tourne une fois par manche, avant le premier expose ; ensuite seul l'effet s'affiche.
			_wheel.visible = Game.talk_index == 0
			if Game.talk_index == 0:
				_wheel.spin_to(Game.round_event, maxf(Game.time_left - 2.0, 1.0))
			else:
				_wheel.show_at(Game.round_event)
		Game.Phase.TALK:
			_enter_play()
		_:
			_show_overview()
	_refresh_avatars()
	_apply_round_event()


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
		_update_local_avatar()
		_move_camera(_walking_camera(), camera_move_time)
	else:
		_seat = _stage.get_node_or_null("Audience/Seat%d" % Net.player_slot(Net.local_id())) as Node3D
		_seated = _seat != null
		_anchor = _marker_transform("Audience/Seat%d/CameraPoint" % Net.player_slot(Net.local_id()))
		_move_camera(_seat_camera(), camera_move_time)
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


## Camera aux yeux du corps qui marche, tournee selon le regard. Balancement reduit
## (Parametres) : les yeux fixes du corps, sans suivre la tete animee.
func _walking_camera() -> Transform3D:
	var eyes := _walker.get_eye_position() if Profile.reduced_bobbing else _eye_position(_walker.get_eye_position())
	return Transform3D(Basis(Vector3.UP, _walker.yaw) * Basis(Vector3.RIGHT, _pitch), eyes)


## Camera assise : orientation du CameraPoint du siege plus le regard, depuis les yeux de
## son avatar assis.
func _seat_camera() -> Transform3D:
	return Transform3D(_anchor.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), _eye_position(_anchor.origin))


## Yeux de l'avatar du joueur local : la camera suit sa tete animee. `fallback` sans avatar.
func _eye_position(fallback: Vector3) -> Vector3:
	var own := _avatar_of(Net.local_id())
	return own.get_eye_position() if own != null else fallback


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
	avatar.player_id = id
	# VPN ON (roue des evenements) : pas de nom, la couleur d'un autre, pas de chapeau.
	var vpn := TalkEvents.active(TalkEvents.VPN)
	avatar.player_color = TalkEvents.vpn_colors(Net.player_ids(), Game.round_index).get(id, Net.player_color(id)) if vpn else Net.player_color(id)
	avatar.display_name = "" if vpn else Net.player_name(id)
	avatar.set_hat(&"" if vpn else StringName(Net.player_hat(id)))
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
	_move_camera(_seat_camera(), 0.35)


# =============================================================================
# Entrees
# =============================================================================

## Le regard a la souris passe avant tout le reste (_input et non _unhandled_input) : aucun
## element de l'affichage ne peut avaler le mouvement de la souris.
func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or Game.phase != Game.Phase.TALK or _view != View.PLAY:
		return
	if _fx.radial.is_open():
		_fx.radial.feed(motion.relative)  # menu radial ouvert : la souris choisit, la camera ne bouge pas
		get_viewport().set_input_as_handled()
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
	if event.is_action_pressed(&"radial_menu") and not Game.is_local_speaker():
		_fx.radial.open(_radial_entries(), _item)
		return
	if event.is_action_released(&"radial_menu") and _fx.radial.is_open():
		_select_item(_fx.radial.close())
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed(&"toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else Input.MOUSE_MODE_CAPTURED
		_stop_drawing()
		return
	if event is InputEventMouseButton and event.pressed and not captured:
		Input.mouse_mode = _grab_mode()
		return
	# Le clic droit sert a viser (action "aim") quand on tient de quoi viser ; Tab reste.
	if event.is_action_pressed(&"talk_phone") and not (event.is_action(&"aim") and ItemEffects.can_aim(_hand())):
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
	elif event.is_action_pressed(&"talk_throw") and not _fx.radial.is_open():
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
	_walker.controls_enabled = in_control
	if _seated and in_control and _walker.wants_to_move():
		_stand_up()
	# L'avatar d'abord : la camera suit sa tete.
	_update_local_avatar()
	if _camera_tween == null or not _camera_tween.is_running():
		_camera.global_transform = _seat_camera() if _seated else _walking_camera()
	_update_remote_avatars(delta)
	_fx.update(_hand())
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
	if index < 0 or index >= _items().size():
		return
	_item = index
	_hud.set_item(index)


## Le joueur local lance l'objet choisi dans la direction qu'il vise.
func _throw() -> void:
	var definition := _chosen_item()
	if definition == null or Time.get_ticks_msec() < _throw_ready_at:
		return
	_throw_ready_at = Time.get_ticks_msec() + int(throw_cooldown * 1000.0)
	_launch_own(definition, _fx.throw_origin(), _fx.throw_direction(definition.loft) * definition.speed)


## Ce que le joueur local a en main (voir ItemEffects.update) : un objet du catalogue.
func _hand() -> StringName:
	return ItemEffects.THROWABLE if _chosen_item() != null else &""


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
	_launch_own(definition, origin, ItemEffects.lob(origin, target, definition))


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
	_fx.spawn_projectile(Net.local_id(), definition, origin, velocity)
	Game.send_throw(definition.id, origin, velocity)


func _on_item_thrown(player_id: int, item_id: StringName, origin: Vector3, velocity: Vector3) -> void:
	var definition: ThrowableDef = Game.throwables.find(item_id) if Game.throwables != null else null
	if definition != null and Game.phase == Game.Phase.TALK:
		_fx.spawn_projectile(player_id, definition, origin, velocity)


## Un objet vient de toucher quelqu'un ou le decor. Une tomate en pleine tete fait reagir
## la salle ; si c'est la tete du joueur local, son ecran est barbouille un moment.
func _on_projectile_landed(projectile: Projectile, avatar: Avatar, on_head: bool) -> void:
	# L'hote fait voler tous les objets : il compte les coups pour les etoiles bonus.
	if Net.is_host() and avatar != null and avatar.player_id != 0:
		if on_head:
			Game.add_stat(projectile.thrower_id, "head_hits")
		if avatar.player_id == Game.speaker_id:
			Game.add_stat(avatar.player_id, "speaker_hits")
	var definition := projectile.definition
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
# Lancers (ItemEffects) et roue des evenements (TalkEvents)
# =============================================================================

func _build_item_fx() -> void:
	_fx = ItemEffects.new()
	_fx.phases = [Game.Phase.TALK]
	_fx.camera = _camera
	_fx.world = _projectile_root
	_fx.projectile_scene = projectile_scene
	_fx.throw_offset = throw_offset
	_fx.avatar_of = _avatar_of
	add_child(_fx)
	_fx.setup(_hud.get_parent(), _hud.theme)
	_fx.projectile_landed.connect(_on_projectile_landed)


## Choix du menu radial (touche maintenue) : les objets lancables.
func _radial_entries() -> Array:
	var entries: Array = []
	var items := _items()
	for i in items.size():
		entries.append({"icon": items[i].icon, "name": tr(items[i].display_name), "index": i})
	return entries


## Roue et texte de l'evenement, sous le sujet de la carte d'annonce.
func _build_wheel() -> void:
	var box := _intro_card.get_node("Panel/VBox") as VBoxContainer
	_wheel = EventWheel.new()
	box.add_child(_wheel)
	_event_label = Label.new()
	_event_label.theme_type_variation = &"BigWhite"
	_event_label.add_theme_font_size_override("font_size", 40)
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_label.custom_minimum_size = Vector2(0, 110)
	box.add_child(_event_label)
	_wheel.stopped.connect(func(index: int) -> void:
		var event: Dictionary = TalkEvents.DEFS[index]
		_event_label.text = "%s\n%s" % [tr(event["name"]), tr(event["text"])]
		_event_label.add_theme_color_override("font_color", event["color"])
		# VPN ON : le nom de l'orateur disparait des que la roue le revele.
		if TalkEvents.id_at(index) == TalkEvents.VPN:
			_show_intro_name(true)
		Sfx.play("notify"))


func _show_intro_name(hidden: bool) -> void:
	_intro_name.text = "???" if hidden else Net.player_name(Game.speaker_id)
	_intro_name.add_theme_color_override("font_color", Color.WHITE if hidden else Net.player_color(Game.speaker_id))


## Effets de l'evenement de la manche, appliques sur chaque machine pendant les exposes et
## retires aux autres phases. Bonus Points est compte par l'hote au vote.
func _apply_round_event() -> void:
	# VPN ON : voix d'extraterrestre, tres grave ou tres aigue selon le joueur.
	var vpn := TalkEvents.active(TalkEvents.VPN)
	for id in Net.player_ids():
		if vpn:
			Voice.set_effect(id, TalkEvents.vpn_pitch(id, Game.round_index), true)
		else:
			Voice.set_effect(id)
	# Hear no Larp : l'orateur n'entend rien (bus Master coupe chez lui).
	AudioServer.set_bus_mute(0, TalkEvents.active(TalkEvents.DEAF) and Game.is_local_speaker())
	# Closed Book : le telephone relit l'etat (notes cachees).
	_phone.refresh()
