extends Node3D
## Ecran de la conference : exposes (TALK_INTRO, TALK), vote, resultats, classement final.
##
## La scene (res://scenes/world/ted_stage.tscn) contient 8 sieges de public avec leur
## avatar, et un `SpeakerAvatar` sur l'estrade qui prend l'apparence de l'orateur.
##
## Pendant un expose, tout le monde regarde a la premiere personne, souris capturee :
##   - l'orateur est sur l'estrade. En visant l'ecran geant et en maintenant le clic,
##     il dessine dessus (les traits partent par Game.send_stroke).
##   - le public est assis, voit la scene habillee comme un direct, et peut reagir avec
##     les touches 1 a 4 (les reactions s'affichent aussi dans le chat du direct).
##   - tout le monde peut sortir son telephone (Tab ou clic droit) pour relire ses notes :
##     les autres voient le telephone dans la main du pion.

enum View { OVERVIEW, SEAT, SPEAKER }

## Radians de rotation par pixel de souris.
@export var mouse_sensitivity: float = 0.0025
## Angle maximal de rotation de la tete d'un spectateur, de chaque cote, en degres.
@export var seat_yaw_limit: float = 115.0
## Angle maximal vers le haut et vers le bas, en degres.
@export var pitch_limit: float = 65.0
## Epaisseur du feutre sur l'ecran geant, en pixels de l'ecran (1280x720).
@export var marker_width: float = 8.0
## Duree du mouvement de camera entre deux points de vue, en secondes.
@export var camera_move_time: float = 0.9

const LOOK_SEND_INTERVAL := 0.1
const STROKE_SEND_INTERVAL := 0.06
const EMOTE_SOUNDS := {&"clap": "applause", &"laugh": "laugh", &"boo": "boo", &"what": "what"}

var _view := View.OVERVIEW
var _anchor := Transform3D.IDENTITY
var _yaw := 0.0
var _pitch := 0.0
var _camera_tween: Tween

var _marker_color := 0
var _drawing := false
var _stroke_begins := true
var _pending := PackedVector2Array()
var _last_point := Vector2.INF
var _stroke_timer := 0.0
var _look_timer := 0.0
var _last_sent_look := Vector2.INF
var _last_sent_pointer := Vector2.INF
## id du joueur -> vrai s'il a son telephone sorti.
var _phones_up: Dictionary = {}

@onready var _stage: Node3D = %Stage
@onready var _camera: Camera3D = %Camera
@onready var _hud: Control = %TalkHud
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
	Game.look_updated.connect(_on_look_updated)
	Game.emote_played.connect(_on_emote_played)
	Game.phone_updated.connect(_on_phone_updated)
	_leave_button.pressed.connect(Net.leave)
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
	# Chaque expose commence telephones ranges, chez tout le monde.
	_phones_up.clear()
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
			_set_view(View.OVERVIEW)
			Sfx.play("applause", -10.0)
		Game.Phase.TALK:
			_set_view(View.SPEAKER if Game.is_local_speaker() else View.SEAT)
		_:
			_set_view(View.OVERVIEW)
	_refresh_avatars()


func _set_view(view: View) -> void:
	_view = view
	_yaw = 0.0
	_pitch = 0.0
	match view:
		View.OVERVIEW:
			_anchor = _overview_transform()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		View.SEAT:
			_anchor = _marker_transform("Audience/Seat%d/CameraPoint" % Net.player_slot(Net.local_id()))
			Input.mouse_mode = _grab_mode()
		View.SPEAKER:
			_anchor = _marker_transform("SpeakerCameraPoint")
			Input.mouse_mode = _grab_mode()
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "global_transform", _anchor, camera_move_time)


func _overview_transform() -> Transform3D:
	return _marker_transform("OverviewCamera")


func _marker_transform(path: String) -> Transform3D:
	var marker := _stage.get_node_or_null(path) as Node3D
	return marker.global_transform if marker != null else _camera.global_transform


# =============================================================================
# Avatars
# =============================================================================

func _refresh_avatars() -> void:
	var on_stage := Game.phase == Game.Phase.TALK_INTRO or Game.phase == Game.Phase.TALK
	var speaker := Game.speaker_id if on_stage else 0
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
			avatar.set_body_visible(not (_view == View.SEAT and by_slot[slot] == Net.local_id()))
		avatar.set_phone_visible(occupied and bool(_phones_up.get(by_slot.get(slot, 0), false)))
	if _speaker_avatar != null:
		_speaker_avatar.visible = speaker != 0 and Net.players.has(speaker)
		if _speaker_avatar.visible:
			_dress(_speaker_avatar, speaker)
			_speaker_avatar.set_laser_visible(true)
			_speaker_avatar.set_body_visible(not (_view == View.SPEAKER and speaker == Net.local_id()))
		_speaker_avatar.set_phone_visible(_speaker_avatar.visible and bool(_phones_up.get(speaker, false)))


func _dress(avatar: Avatar, id: int) -> void:
	avatar.player_color = Net.player_color(id)
	avatar.display_name = Net.player_name(id)
	avatar.set_hat(StringName(Net.player_hat(id)))
	avatar.emoji = Net.player_emoji(id)


func _seat_avatar(slot: int) -> Avatar:
	return _stage.get_node_or_null("Audience/Seat%d/Avatar" % slot) as Avatar


## L'avatar qui represente ce joueur en ce moment (sur l'estrade ou dans le public).
func _avatar_of(id: int) -> Avatar:
	if not Net.players.has(id):
		return null
	if id == Game.speaker_id and _speaker_avatar != null and _speaker_avatar.visible:
		return _speaker_avatar
	return _seat_avatar(Net.player_slot(id))


func _on_look_updated(player_id: int, yaw: float, pitch: float) -> void:
	var avatar := _avatar_of(player_id)
	if avatar != null:
		avatar.set_look(yaw, pitch)


func _on_emote_played(player_id: int, emote: StringName) -> void:
	var avatar := _avatar_of(player_id)
	if avatar != null:
		avatar.play_emote(emote)
	if EMOTE_SOUNDS.has(emote):
		Sfx.play(EMOTE_SOUNDS[emote], -8.0)
	# La reaction passe aussi dans le chat du direct.
	if Avatar.EMOTES.has(emote) and Net.players.has(player_id):
		Game.post_chat(Net.player_name(player_id), tr(Avatar.EMOTES[emote]["text"]), Net.player_color(player_id))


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
# Entrees
# =============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if Game.phase != Game.Phase.TALK:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -deg_to_rad(pitch_limit), deg_to_rad(pitch_limit))
		if _view == View.SEAT:
			_yaw = clampf(_yaw, -deg_to_rad(seat_yaw_limit), deg_to_rad(seat_yaw_limit))
		return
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
	if _view == View.SPEAKER:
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
		elif slot >= 0:
			_marker_color = slot
			_hud.call(&"set_marker_color", slot)
	elif slot >= 0:
		var emote := StringName(Game.EMOTES[slot])
		_on_emote_played(Net.local_id(), emote)
		Game.send_emote(emote)


## Renvoie 0 a 3 si l'evenement est l'appui sur une des touches 1 a 4, sinon -1.
func _pressed_slot(event: InputEvent) -> int:
	for i in 4:
		if event.is_action_pressed(StringName("slot_%d" % (i + 1))):
			return i
	return -1


func _process(delta: float) -> void:
	# Le bouton pour quitter n'apparait que quand la souris est libre.
	_leave_button.visible = Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	if Game.phase != Game.Phase.TALK or _view == View.OVERVIEW:
		return
	if _camera_tween == null or not _camera_tween.is_running():
		_camera.global_transform = Transform3D(
			_anchor.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), _anchor.origin)
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = LOOK_SEND_INTERVAL
		var look := Vector2(_yaw, _pitch)
		if not look.is_equal_approx(_last_sent_look):
			_last_sent_look = look
			Game.send_look(_yaw, _pitch)
		if _view == View.SPEAKER:
			_send_pointer()
	if _view == View.SPEAKER:
		_update_drawing(delta)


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
## piegerait le curseur du joueur.
func _grab_mode() -> Input.MouseMode:
	return Input.MOUSE_MODE_VISIBLE if Args.has("bot") else Input.MOUSE_MODE_CAPTURED
