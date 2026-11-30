extends Node
## Chat vocal (autoload Voice) : le micro de chaque joueur part aux autres en passant par
## l'hote, comme les positions (Game._relay). Marche en ENet comme en Steam.
##
## Capture : AudioStreamMicrophone sur un bus "Mic" coupe (on ne s'entend pas soi-meme), lu
## par un AudioEffectCapture. Le son est ramene a 16 kHz mono et code en mu-law (8 bits par
## echantillon, 16 Ko/s), par paquets de 20 ms, seulement quand le joueur parle (seuil de
## volume, avec un temps de maintien pour ne pas couper les fins de mots).
## Lecture : un AudioStreamPlayer par joueur distant, sur son propre bus "Voice <id>" ; le
## premier effet de ce bus est un AudioEffectPitchShift, que set_effect regle (voix
## d'extraterrestre du VPN, roue des evenements), avec un tremolo applique a la lecture.
## Les bots et les instances sans fenetre n'ecoutent ni ne parlent.

## Un paquet de voix a recu de quelqu'un (pour un indicateur "il parle").
signal speaking(player_id: int)

const RATE := 16000
const FRAME := 320  ## 20 ms a 16 kHz
const MIC_BUS := &"Mic"
## Volume (RMS, de 0 a 1) a partir duquel on considere que le joueur parle.
const VAD_THRESHOLD := 0.012
## Temps pendant lequel on continue d'envoyer apres la derniere syllabe, en secondes.
const VAD_HANG := 0.35
## Retard de lecture absorbant les a-coups du reseau, en secondes.
const PLAYBACK_BUFFER := 0.4
const VOICE_CHANNEL := 4
## Tremolo des voix filtrees : battements par seconde, et part du volume qui ondule.
const TREMOLO_RATE := 9.0
const TREMOLO_DEPTH := 0.7

var _capture: AudioEffectCapture
var _mic: AudioStreamPlayer
var _ratio := 1.0
var _phase := 0.0
var _acc := 0.0
var _acc_n := 0
var _pending := PackedFloat32Array()
var _hang := 0.0
## id du joueur distant -> { "player": AudioStreamPlayer, "playback", "bus": StringName }
var _remote: Dictionary = {}
var _enabled := false


func _ready() -> void:
	if Args.has("bot") or DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_ratio = AudioServer.get_mix_rate() / RATE
	var bus := AudioServer.get_bus_index(MIC_BUS)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, MIC_BUS)
		AudioServer.add_bus_effect(bus, AudioEffectCapture.new())
	AudioServer.set_bus_mute(bus, true)
	_capture = AudioServer.get_bus_effect(bus, 0) as AudioEffectCapture
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = MIC_BUS
	add_child(_mic)
	Net.players_changed.connect(_sync_players)
	Net.session_ended.connect(func(_reason: String) -> void: _sync_players())
	Profile.changed.connect(_apply_enabled)
	_apply_enabled()


## Reglages de voix des Parametres : micro (actif, appareil) et volume des voix recues.
## Le gain est lu a chaque paquet (_process).
func _apply_enabled() -> void:
	if Profile.mic_device in AudioServer.get_input_device_list() and AudioServer.input_device != Profile.mic_device:
		AudioServer.input_device = Profile.mic_device
	for entry: Dictionary in _remote.values():
		(entry["player"] as AudioStreamPlayer).volume_db = _voice_db()
	_enabled = Profile.voice_enabled
	if _enabled and not _mic.playing:
		_mic.play()
	elif not _enabled and _mic.playing:
		_mic.stop()
		_capture.clear_buffer()


## Filtre la voix d'un joueur : hauteur (1 = normale), tremolo, coupee. set_effect(id) la
## remet normale. Effet local : chaque machine l'applique elle-meme.
func set_effect(player_id: int, pitch: float = 1.0, tremolo: bool = false, muted: bool = false) -> void:
	var entry: Dictionary = _remote.get(player_id, {})
	if entry.is_empty():
		return
	var bus := AudioServer.get_bus_index(entry["bus"])
	AudioServer.set_bus_mute(bus, muted)
	var effect := AudioServer.get_bus_effect(bus, 0) as AudioEffectPitchShift
	effect.pitch_scale = pitch
	entry["tremolo"] = tremolo


func _process(_delta: float) -> void:
	if not _enabled or not Net.is_active():
		if _capture != null:
			_capture.clear_buffer()
		return
	var available := _capture.get_frames_available()
	if available <= 0:
		return
	# 48 kHz stereo -> 16 kHz mono : moyenne de chaque groupe d'echantillons (filtre simple).
	for frame in _capture.get_buffer(available):
		_acc += (frame.x + frame.y) * 0.5
		_acc_n += 1
		_phase += 1.0
		if _phase >= _ratio:
			_phase -= _ratio
			_pending.append(_acc / _acc_n * Profile.mic_gain)
			_acc = 0.0
			_acc_n = 0
	while _pending.size() >= FRAME:
		var chunk := _pending.slice(0, FRAME)
		_pending = _pending.slice(FRAME)
		var energy := 0.0
		for s in chunk:
			energy += s * s
		if sqrt(energy / FRAME) >= VAD_THRESHOLD:
			_hang = VAD_HANG
		elif _hang > 0.0:
			_hang -= float(FRAME) / RATE
		if _hang > 0.0:
			_req_voice.rpc_id(1, encode(chunk))


## Vrai si ce joueur parle en ce moment (indicateur a cote de son nom).
func is_speaking(player_id: int) -> bool:
	if not Net.is_active():
		return false
	if player_id == Net.local_id():
		return _enabled and _hang > 0.0
	return Time.get_ticks_msec() - int(_remote.get(player_id, {}).get("last", -100_000)) < 300


func _voice_db() -> float:
	return linear_to_db(maxf(Profile.voice_volume, 0.001))


# --- Joueurs distants ------------------------------------------------------------

## Un lecteur et un bus par joueur distant, ni plus ni moins.
func _sync_players() -> void:
	for id: int in _remote.keys():
		if not Net.players.has(id) or not Net.is_active():
			var entry: Dictionary = _remote[id]
			(entry["player"] as Node).queue_free()
			AudioServer.remove_bus(AudioServer.get_bus_index(entry["bus"]))
			_remote.erase(id)
	if not Net.is_active():
		return
	for id: int in Net.players:
		if id == Net.local_id() or _remote.has(id) or bool(Net.players[id].get("bot", false)):
			continue
		var bus_name := StringName("Voice %d" % id)
		AudioServer.add_bus()
		var bus := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, bus_name)
		AudioServer.set_bus_send(bus, &"Master")
		var pitch := AudioEffectPitchShift.new()
		pitch.pitch_scale = 1.0
		AudioServer.add_bus_effect(bus, pitch)
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = RATE
		generator.buffer_length = 1.0
		var player := AudioStreamPlayer.new()
		player.stream = generator
		player.bus = bus_name
		player.volume_db = _voice_db()
		add_child(player)
		player.play()
		_remote[id] = {"player": player, "playback": player.get_stream_playback(), "bus": bus_name}


func _play(player_id: int, data: PackedByteArray) -> void:
	var entry: Dictionary = _remote.get(player_id, {})
	if entry.is_empty():
		return
	var playback := entry["playback"] as AudioStreamGeneratorPlayback
	var samples := decode(data)
	# Apres un silence, on laisse un petit matelas avant de jouer : le reseau a des a-coups.
	var now := Time.get_ticks_msec()
	if now - int(entry.get("last", 0)) > 250:
		var silence := PackedVector2Array()
		silence.resize(int(RATE * PLAYBACK_BUFFER))
		playback.push_buffer(silence)
	# Tremolo : le volume ondule (voix d'extraterrestre).
	if entry.get("tremolo", false):
		var t: float = entry.get("tremolo_t", 0.0)
		for i in samples.size():
			samples[i] *= 1.0 - TREMOLO_DEPTH * 0.5 * (1.0 + sin(TAU * TREMOLO_RATE * t))
			t += 1.0 / RATE
		entry["tremolo_t"] = fmod(t, 1.0 / TREMOLO_RATE)
	var frames := PackedVector2Array()
	frames.resize(samples.size())
	for i in samples.size():
		frames[i] = Vector2(samples[i], samples[i])
	if playback.can_push_buffer(frames.size()):
		playback.push_buffer(frames)
	entry["last"] = now
	speaking.emit(player_id)


# --- Reseau ----------------------------------------------------------------------

@rpc("any_peer", "call_local", "unreliable_ordered", VOICE_CHANNEL)
func _req_voice(data: PackedByteArray) -> void:
	if not multiplayer.is_server() or data.size() != FRAME:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	# 50 paquets par seconde en temps normal : au-dela du double, c'est du flood.
	if not Net.players.has(sender) or Game.is_flooding(sender, &"voice", 100):
		return
	Game.add_stat(sender, "voice")  # paquets de 20 ms : Chatterbox (BonusStars)
	for id: int in Net.players:
		if id == sender:
			continue
		if id == multiplayer.get_unique_id():
			_play(sender, data)
		else:
			_rpc_voice.rpc_id(id, sender, data)


@rpc("authority", "call_remote", "unreliable_ordered", VOICE_CHANNEL)
func _rpc_voice(player_id: int, data: PackedByteArray) -> void:
	if data.size() == FRAME:  # l'hote aussi peut etre un inconnu (matchmaking)
		_play(player_id, data)


# --- Codage mu-law (G.711) -------------------------------------------------------

const _MU := 255.0


static func encode(samples: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(samples.size())
	for i in samples.size():
		var s := clampf(samples[i], -1.0, 1.0)
		var m := signf(s) * log(1.0 + _MU * absf(s)) / log(1.0 + _MU)
		out[i] = clampi(int(roundf((m + 1.0) * 127.5)), 0, 255)
	return out


static func decode(data: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(data.size())
	for i in data.size():
		var m := float(data[i]) / 127.5 - 1.0
		out[i] = signf(m) * (pow(1.0 + _MU, absf(m)) - 1.0) / _MU
	return out
