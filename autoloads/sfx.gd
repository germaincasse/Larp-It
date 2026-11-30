extends Node
## Lecture des effets sonores par nom : `Sfx.play("ui_click")`.
## Les sons vivent dans res://assets/audio/sfx/<nom>.wav (ou .ogg / .mp3). Un son absent
## est ignore sans erreur. Tous les sons viennent de banques libres de droits :
## leur origine et leur licence sont listees dans res://assets/audio/CREDITS.md.

const SFX_DIR := "res://assets/audio/sfx/"
const EXTENSIONS: PackedStringArray = [".wav", ".ogg", ".mp3"]
const POOL_SIZE := 12
## Bus audio (default_bus_layout.tres) : leur volume se regle dans les parametres.
const SFX_BUS := &"Sfx"
const MUSIC_BUS := &"Music"
## Le meme son relance moins de DEDUPE_MSEC ms apres est ignore.
const DEDUPE_MSEC := 30

var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _cache: Dictionary = {}  ## nom -> AudioStream (ou null si absent)
var _loops: Dictionary = {}  ## nom -> AudioStreamPlayer
## nom -> heure (ms) ou il a ete joue pour la derniere fois (voir DEDUPE_MSEC).
var _played_at: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.bus = SFX_BUS
		add_child(player)
		_pool.append(player)
	get_tree().node_added.connect(_on_node_added)


## Tout bouton du jeu sonne au survol et au clic. Le clic part en differe : si le script du
## bouton joue deja son propre son, il passe d'abord et celui-ci est ignore (DEDUPE_MSEC).
func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null:
		return
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			play("ui_hover", -14.0))
	button.pressed.connect(func() -> void: play.call_deferred("ui_click", -6.0))


func play(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream := _get_stream(sfx_name)
	if stream == null:
		return
	# Deux fois le meme son au meme instant ne ferait que doubler le volume.
	var now := Time.get_ticks_msec()
	if now - int(_played_at.get(sfx_name, -DEDUPE_MSEC)) < DEDUPE_MSEC:
		return
	_played_at[sfx_name] = now
	var player := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


## Son place dans le monde 3D (entendu depuis la camera courante), ex. les pas des autres.
## Pas de DEDUPE_MSEC ici : deux joueurs peuvent poser le pied au meme instant.
func play_at(sfx_name: String, position: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream := _get_stream(sfx_name)
	if stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.bus = SFX_BUS
	player.max_distance = 30.0
	add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free)
	player.play()


## Joue une variante au hasard : play_random("key_type", 3) joue key_type_1..3.
func play_random(prefix: String, count: int, volume_db: float = 0.0) -> void:
	play("%s_%d" % [prefix, randi_range(1, count)], volume_db, randf_range(0.95, 1.05))


## `fade` : secondes de fondu d'entree (0 = demarre a plein volume).
## `bus` : MUSIC_BUS pour une musique, sinon c'est un effet sonore.
func play_loop(sfx_name: String, volume_db: float = 0.0, fade: float = 0.0, bus: StringName = SFX_BUS) -> void:
	if _loops.has(sfx_name):
		return
	var stream := _get_stream(sfx_name)
	if stream == null:
		return
	var looped: AudioStream = stream.duplicate()
	if looped is AudioStreamWAV:
		var wav := looped as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif looped is AudioStreamOggVorbis:
		(looped as AudioStreamOggVorbis).loop = true
	elif looped is AudioStreamMP3:
		(looped as AudioStreamMP3).loop = true
	var player := AudioStreamPlayer.new()
	player.stream = looped
	player.volume_db = volume_db
	player.bus = bus
	add_child(player)
	player.play()
	_loops[sfx_name] = player
	if fade > 0.0:
		var target := player.volume_linear
		player.volume_linear = 0.0
		create_tween().tween_property(player, "volume_linear", target, fade)


## `fade` : secondes de fondu de sortie (0 = coupe net).
func stop_loop(sfx_name: String, fade: float = 0.0) -> void:
	if not _loops.has(sfx_name):
		return
	var player: AudioStreamPlayer = _loops[sfx_name]
	_loops.erase(sfx_name)
	if fade <= 0.0:
		player.queue_free()
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_linear", 0.0, fade)
	tween.tween_callback(player.queue_free)


func stop_all_loops() -> void:
	for sfx_name: String in _loops.keys():
		stop_loop(sfx_name)


func _get_stream(sfx_name: String) -> AudioStream:
	if not _cache.has(sfx_name):
		_cache[sfx_name] = null
		for extension: String in EXTENSIONS:
			var path := SFX_DIR + sfx_name + extension
			if ResourceLoader.exists(path):
				_cache[sfx_name] = load(path)
				break
	return _cache[sfx_name]
