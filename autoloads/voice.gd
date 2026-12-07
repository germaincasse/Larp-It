extends Node
## Chat vocal (autoload Voice) : le micro de chaque joueur part aux autres en passant par
## l'hote, comme les positions (Game._relay). Marche en ENet comme en Steam.
##
## Capture : AudioStreamMicrophone sur un bus "Mic" coupe (on ne s'entend pas soi-meme), lu
## par un AudioEffectCapture. Le son est filtre et ramene a 24 kHz mono (VoiceDsp), puis code
## en mu-law (8 bits par echantillon, 24 Ko/s), par paquets de 20 ms, seulement quand le
## joueur parle (seuil de volume, avec un temps de maintien pour ne pas couper les fins de
## mots, et les PREROLL_FRAMES paquets d'avant pour ne pas couper les debuts).
## Lecture : un AudioStreamPlayer par joueur distant, sur son propre bus "Voice <id>" ; le
## premier effet de ce bus est un AudioEffectPitchShift, que set_effect regle (voix
## d'extraterrestre du VPN, roue des evenements), avec un tremolo applique a la lecture.
## Les bots et les instances sans fenetre n'ecoutent ni ne parlent.

## Un paquet de voix a recu de quelqu'un (pour un indicateur "il parle").
signal speaking(player_id: int)
## Un micro vient d'etre coupe ou rallume : le sien (touche toggle_mute, Parametres) ou celui
## d'un autre joueur (etat relaye par l'hote). Les icones micro barre (MicOffBadge) suivent.
signal mute_changed

## Action qui coupe et rallume le micro en partie (M par defaut, project.godot).
const TOGGLE_MUTE_ACTION := &"toggle_mute"

## 24 kHz : la voix garde ses consonnes (jusqu'a 10 kHz) ; 16 kHz faisait telephone.
const RATE := 24000
const FRAME := 480  ## 20 ms a 24 kHz
## Paquets gardes pendant le silence et envoyes quand la parole commence : le premier
## paquet assez fort arrive deja en plein mot.
const PREROLL_FRAMES := 2
## Tampon du micro, en secondes : une image lente (chargement, fenetre redimensionnee)
## ne doit pas faire perdre de son (0.1 s par defaut dans AudioEffectCapture).
const CAPTURE_BUFFER := 0.5
const MIC_BUS := &"Mic"
## Volume (RMS, de 0 a 1) a partir duquel on considere que le joueur parle.
const VAD_THRESHOLD := 0.012
## Temps pendant lequel on continue d'envoyer apres la derniere syllabe, en secondes.
const VAD_HANG := 0.35
## Retard de lecture absorbant les a-coups du reseau, en secondes.
const PLAYBACK_BUFFER := 0.4
## Taille du tampon de lecture d'une voix, et retard au-dela duquel on le vide (secondes).
const GENERATOR_LENGTH := 1.0
const MAX_LATENCY := 0.8
const VOICE_CHANNEL := 4
## Tremolo des voix filtrees : battements par seconde, et part du volume qui ondule.
const TREMOLO_RATE := 9.0
const TREMOLO_DEPTH := 0.7
## Volume (RMS) d'une voix forte : niveau 1 de speaking_level.
const LOUD_RMS := 0.15
## Duree (ms) pendant laquelle on garde le volume des paquets recus.
const LEVEL_HISTORY_MS := 1000
## --fake-voice : duree (s) d'un tour de parole simule, silence compris.
const FAKE_CYCLE := 4.0

var _capture: AudioEffectCapture
var _mic: AudioStreamPlayer
var _dsp: VoiceDsp
var _pending := PackedFloat32Array()
## Derniers paquets codes pendant le silence (PREROLL_FRAMES), du plus ancien au plus recent.
var _preroll: Array[PackedByteArray] = []
var _hang := 0.0
## id du joueur distant -> { "player": AudioStreamPlayer, "playback", "bus": StringName }
var _remote: Dictionary = {}
var _enabled := false
## Volume du dernier paquet capture chez soi (0..1, voir _normalized_level).
var _level := 0.0
## Option de dev --fake-voice : tout le monde semble parler a tour de role (sans micro).
var _fake := false
## Micro coupe en partie (touche toggle_mute) : plus rien ne part, mais le micro reste ouvert
## pour repartir sans delai. Distinct du reglage des Parametres (Profile.voice_enabled) et
## pas sauvegarde : retour du test du 2026-12-06, on coupe le temps d'une conversation a
## cote, pas pour toujours. Garde d'une partie a l'autre tant que le jeu tourne.
var muted := false
## Joueurs dont le micro est coupe (touche ou Parametres) : id -> true. Tenu par l'hote, qui
## le renvoie a tous a chaque changement (_rpc_muted) ; pas dans Net.players, pour ne pas
## renvoyer tout le registre a chaque appui.
var _muted_players: Dictionary = {}
## Dernier etat de is_mic_off annonce par mute_changed, et envoye a l'hote cette session
## (-1 : rien d'envoye encore, 0 ou 1 sinon).
var _shown_mic_off := false
var _sent_mic_off := -1


func _ready() -> void:
	_fake = Args.has("fake-voice")
	# L'etat des micros coupes passe aussi par un hote sans fenetre (bots, tests) : branche
	# avant le retour anticipe ci-dessous.
	Net.players_changed.connect(_on_players_changed_mute)
	Net.session_ended.connect(func(_reason: String) -> void:
		_muted_players.clear()
		_sent_mic_off = -1
		mute_changed.emit())
	if Args.has("bot") or DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_dsp = VoiceDsp.new(AudioServer.get_mix_rate(), RATE)
	var bus := AudioServer.get_bus_index(MIC_BUS)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, MIC_BUS)
		var capture := AudioEffectCapture.new()
		capture.buffer_length = CAPTURE_BUFFER
		AudioServer.add_bus_effect(bus, capture)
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
	_on_mic_off_changed()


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
	# Meme a 1.0, l'effet traite le son (voix doublee, metallique) : coupe s'il ne sert pas.
	AudioServer.set_bus_effect_enabled(bus, 0, not is_equal_approx(pitch, 1.0))
	entry["tremolo"] = tremolo


func _process(_delta: float) -> void:
	if not _enabled or muted or not Net.is_active():
		if _capture != null:
			_capture.clear_buffer()
		return
	var available := _capture.get_frames_available()
	if available <= 0:
		return
	_pending.append_array(_dsp.process(_capture.get_buffer(available), Profile.mic_gain))
	while _pending.size() >= FRAME:
		var chunk := _pending.slice(0, FRAME)
		_pending = _pending.slice(FRAME)
		var rms := _rms(chunk)
		_level = _normalized_level(rms)
		var was_talking := _hang > 0.0
		if rms >= VAD_THRESHOLD:
			_hang = VAD_HANG
		elif _hang > 0.0:
			_hang -= float(FRAME) / RATE
		var packet := encode(chunk)
		if _hang <= 0.0:
			_preroll.append(packet)
			if _preroll.size() > PREROLL_FRAMES:
				_preroll.pop_front()
			continue
		if not was_talking:
			for early in _preroll:
				_req_voice.rpc_id(1, early)
			_preroll.clear()
		_req_voice.rpc_id(1, packet)


## Vrai si ce joueur parle en ce moment (indicateur a cote de son nom).
func is_speaking(player_id: int) -> bool:
	if not Net.is_active():
		return false
	if _fake:
		return _fake_level(player_id) >= 0.0
	if player_id == Net.local_id():
		return _enabled and not muted and _hang > 0.0
	return Time.get_ticks_msec() - int(_remote.get(player_id, {}).get("last", -100_000)) < 300


## Volume de la voix de ce joueur (0 = seuil de parole, 1 = fort), pour animer l'indicateur
## au-dessus de sa tete. Celui d'un joueur distant est pris PLAYBACK_BUFFER plus tot, pour
## tomber avec le son qu'on entend (la lecture garde ce retard sur la reception).
func speaking_level(player_id: int) -> float:
	if not Net.is_active():
		return 0.0
	if _fake:
		return maxf(_fake_level(player_id), 0.0)
	if player_id == Net.local_id():
		return _level if _enabled and not muted and _hang > 0.0 else 0.0
	var entry: Dictionary = _remote.get(player_id, {})
	if entry.is_empty() or not entry.has("level_times"):
		return 0.0
	var heard := Time.get_ticks_msec() - int(PLAYBACK_BUFFER * 1000.0)
	var times: PackedInt64Array = entry["level_times"]
	var values: PackedFloat32Array = entry["level_values"]
	var level := 0.0
	for i in times.size():
		if times[i] > heard:
			break
		level = values[i]
	return level


## Volume (RMS) ramene de 0 au seuil de parole a 1 au volume d'une voix forte.
static func _normalized_level(rms: float) -> float:
	return clampf(inverse_lerp(VAD_THRESHOLD, LOUD_RMS, rms), 0.0, 1.0)


## --fake-voice : chaque joueur parle a tour de role (cycles decales selon son id), volume
## qui ondule. Renvoie -1 quand il se tait.
func _fake_level(player_id: int) -> float:
	var t := Time.get_ticks_msec() / 1000.0 + float(absi(player_id) % 97) * 1.37
	if fmod(t, FAKE_CYCLE) > FAKE_CYCLE * 0.65:
		return -1.0
	return clampf(0.55 + 0.45 * sin(t * 11.0) * sin(t * 3.3 + 1.0), 0.0, 1.0)


func _voice_db() -> float:
	return linear_to_db(maxf(Profile.voice_volume, 0.001))


# --- Micro coupe -----------------------------------------------------------------

## Touche toggle_mute, partout en partie (lobby, recherche, exposes, vote). En _unhandled_input :
## un champ de texte qui a le clavier (chat, bloc-notes, recherche) garde sa lettre M.
func _unhandled_input(event: InputEvent) -> void:
	if Net.is_active() and event.is_action_pressed(TOGGLE_MUTE_ACTION) and not event.is_echo():
		toggle_mute()
		get_viewport().set_input_as_handled()


## Coupe ou rallume le micro tout de suite. Voix desactivee dans les Parametres : la touche la
## reactive, sinon elle ne ferait rien (le micro resterait coupe sous l'icone).
func toggle_mute() -> void:
	if not Profile.voice_enabled:
		muted = false
		Profile.set_voice_enabled(true)  # Profile.changed -> _apply_enabled -> _on_mic_off_changed
	else:
		set_muted(not muted)
	Sfx.play("ui_click", -6.0)


func set_muted(value: bool) -> void:
	if value == muted:
		return
	muted = value
	if muted:
		# Coupe net : la fin de phrase en cours (VAD_HANG) et les paquets d'avance sont jetes.
		_hang = 0.0
		_level = 0.0
		_pending.clear()
		_preroll.clear()
		if _capture != null:
			_capture.clear_buffer()
	_on_mic_off_changed()


## Vrai si le micro du joueur local n'envoie rien : coupe (touche) ou desactive (Parametres).
func is_mic_off() -> bool:
	return muted or not Profile.voice_enabled


## Vrai si ce joueur a coupe son micro (icone micro barre a cote de son nom).
func is_muted(player_id: int) -> bool:
	if Net.is_active() and player_id == Net.local_id():
		return is_mic_off()
	return _muted_players.has(player_id)


func _on_mic_off_changed() -> void:
	var off := is_mic_off()
	if off != _shown_mic_off:
		_shown_mic_off = off
		mute_changed.emit()
	_send_mic_off()


## Annonce a l'hote l'etat du micro local, s'il a change depuis le dernier envoi de la session.
## Les bots et les instances sans fenetre n'ont pas de micro (_mic) : ils n'annoncent rien.
func _send_mic_off() -> void:
	if _mic == null or not Net.is_active():
		return
	var off := 1 if is_mic_off() else 0
	if off == _sent_mic_off:
		return
	_sent_mic_off = off
	_req_mute.rpc_id(1, off == 1)


func _on_players_changed_mute() -> void:
	if not Net.is_active():
		return
	if multiplayer.is_server():
		# Un joueur parti sort de la liste ; un nouveau venu la recoit.
		for id: int in _muted_players.keys():
			if not Net.players.has(id):
				_muted_players.erase(id)
		_broadcast_muted()
	_send_mic_off()


## (hote) Envoie la liste des micros coupes a chaque joueur.
func _broadcast_muted() -> void:
	for id: int in Net.players:
		if id == multiplayer.get_unique_id():
			_rpc_muted(_muted_players)
		else:
			_rpc_muted.rpc_id(id, _muted_players)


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
		AudioServer.set_bus_effect_enabled(bus, 0, false)  # voir set_effect
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = RATE
		generator.buffer_length = GENERATOR_LENGTH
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
	var now := Time.get_ticks_msec()
	_remember_level(entry, now, samples)
	# Paquets arrives en paquet apres un a-coup du reseau : le retard s'accumule jusqu'a
	# deborder (gresillement). Au-dela de MAX_LATENCY, on repart d'un matelas neuf.
	var queued := int(RATE * GENERATOR_LENGTH) - playback.get_frames_available()
	if queued > int(RATE * MAX_LATENCY):
		playback.clear_buffer()
		entry["last"] = 0
	# Apres un silence, on laisse un petit matelas avant de jouer : le reseau a des a-coups.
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


## Garde le volume de chaque paquet recu pendant LEVEL_HISTORY_MS (speaking_level le relit
## avec le retard de la lecture).
func _remember_level(entry: Dictionary, now: int, samples: PackedFloat32Array) -> void:
	var times: PackedInt64Array = entry.get("level_times", PackedInt64Array())
	var values: PackedFloat32Array = entry.get("level_values", PackedFloat32Array())
	var old := 0
	while old < times.size() and now - times[old] > LEVEL_HISTORY_MS:
		old += 1
	times = times.slice(old)
	values = values.slice(old)
	times.append(now)
	values.append(_normalized_level(_rms(samples)))
	entry["level_times"] = times
	entry["level_values"] = values


static func _rms(samples: PackedFloat32Array) -> float:
	if samples.is_empty():
		return 0.0
	var energy := 0.0
	for s in samples:
		energy += s * s
	return sqrt(energy / samples.size())


# --- Reseau ----------------------------------------------------------------------

@rpc("any_peer", "call_local", "unreliable_ordered", VOICE_CHANNEL)
func _req_voice(data: PackedByteArray) -> void:
	if not multiplayer.is_server() or data.size() != FRAME:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	# 50 paquets par seconde en temps normal (plus PREROLL_FRAMES d'un coup au debut d'une
	# phrase) : au-dela du double, c'est du flood.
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


## Un joueur annonce que son micro est coupe (ou rallume). Canal fiable par defaut (0) : un
## etat, pas un flux, il ne doit pas se perdre.
@rpc("any_peer", "call_local", "reliable")
func _req_mute(off: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if not Net.players.has(sender) or Game.is_flooding(sender, &"mute", 10):
		return
	if off == _muted_players.has(sender):
		return
	if off:
		_muted_players[sender] = true
	else:
		_muted_players.erase(sender)
	_broadcast_muted()


@rpc("authority", "call_remote", "reliable")
func _rpc_muted(states: Dictionary) -> void:
	var kept := {}
	for id: Variant in states:
		if id is int:
			kept[id] = true
	_muted_players = kept
	mute_changed.emit()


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
