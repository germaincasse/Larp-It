extends Node
## Toutes les morts de l'orateur (SpeakerDeath) a la suite, dans la vraie salle, sans partie ni bots :
## huit faux joueurs et les memes phases que l'hote envoie. F10 > dev/death_show.
##   Droite / gauche : suivante, precedente     R : rejoue     Espace : pause entre deux

const STAGE := preload("res://scenes/phases/stage_phase.tscn")
const HATS: Array[String] = ["tophat", "headphones", "mushroom", "hardhat", "duck", "wizard", "devil", "cone"]
const SPEAKER := 2
const LONG := 90.0  ## duree de phase : le chrono est gele des que tout le monde a buzze

var _index := -1
var _left := 0.0
var _paused := false
var _room: Node
var _title := Label.new()


func _ready() -> void:
	if Net.is_active():
		Net.leave()
	if Net.host_enet(20000 + randi() % 9000) != OK:
		push_error("Death show: port taken, try again")
		return
	for i in Net.MAX_PLAYERS:
		Net.players[i + 1] = {"id": i + 1, "name": "Player %d" % (i + 1), "color_index": i, "color": Net.PLAYER_COLORS[i],
			"hat": HATS[i], "emoji": Emojis.FACES.keys()[i], "steam_id": 0, "bot": false, "twitch": "", "slot": i}
	Net.players_changed.emit()
	Game.round_event = -1  # pas d'evenement : chacun garde son nom, sa couleur et son chapeau
	Game.rules.buzz_out_delay = INF  # c'est cette scene qui enchaine
	_room = STAGE.instantiate()
	add_child(_room)
	for layer: CanvasLayer in _room.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var camera := Camera3D.new()
	camera.fov = 64.0
	add_child(camera)
	camera.look_at_from_position(Vector3(1.0, 5.0, -4.2), Vector3(0.0, 3.0, 3.0), Vector3.UP)
	camera.make_current()
	_title.add_theme_font_size_override("font_size", 36)
	_title.add_theme_constant_override("outline_size", 10)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.position = Vector2(24, 16)
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.add_child(_title)
	add_child(layer)
	_play(0)


func _exit_tree() -> void:
	SpeakerDeath.forced = -1
	Game.rules.buzz_out_delay = GameRules.new().buzz_out_delay
	Net.leave()


func _process(delta: float) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _index < 0 or _paused:
		return
	_left -= delta
	if _left <= 0.0:
		_play(_index + 1)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _index < 0:
		return
	match key.keycode:
		KEY_RIGHT: _play(_index + 1)
		KEY_LEFT: _play(_index - 1)
		KEY_R: _play(_index)
		KEY_SPACE: _paused = not _paused


func _play(index: int) -> void:
	_index = posmod(index, SpeakerDeath.DEFS.size())
	SpeakerDeath.forced = _index
	_title.text = "%d / %d   %s" % [_index + 1, SpeakerDeath.DEFS.size(), SpeakerDeath.DEFS[_index]["id"]]
	var ids := Net.player_ids()
	Game._rpc_phase(Game.Phase.TALK_INTRO, LONG, {"index": 1, "count": ids.size(), "order": ids, "speaker": SPEAKER,
		"subject": "Blobfish", "image": PackedByteArray()})
	Game._rpc_phase(Game.Phase.TALK, LONG, {})
	_room.set(&"_move_timer", INF)  # personne a qui envoyer sa position
	_left = 0.6 + GameRules.new().buzz_out_delay
	await get_tree().create_timer(0.6).timeout
	if _index != posmod(index, SpeakerDeath.DEFS.size()):
		return
	for id in ids:
		if id != SPEAKER:
			Game.debug_buzz(id)
