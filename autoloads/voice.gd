extends Node
## Chat vocal (autoload Voice) : le micro de chaque joueur part aux autres en passant par
## l'hote, comme les positions (Game._relay). Marche en ENet comme en Steam.
##
## Capture : le tampon du micro est lu directement (AudioServer.get_input_frames), a son propre
## debit (get_input_mix_rate), seulement en partie et chat vocal actif. Plus
## d'AudioStreamMicrophone (test du 2026-12-18, gresillement et bouts de voix rejoues chez
## certains) : sa lecture etait tiree par l'horloge de la sortie son, celle du tampon par
## l'horloge du micro ; des qu'elles derivent (casque USB ou Bluetooth, micro et sortie sur deux
## appareils), sa tete de lecture finissait par doubler l'ecriture et relisait de vieux morceaux
## du tampon circulaire, sans le savoir.
## Le son est filtre et ramene a 24 kHz mono (VoiceDsp), puis code en mu-law (8 bits par
## echantillon, 24 Ko/s), par paquets de 20 ms precedes d'un numero de sequence d'un octet,
## seulement quand le joueur parle (seuil de volume, avec un temps de maintien pour ne pas
## couper les fins de mots, et les PREROLL_FRAMES paquets d'avant pour ne pas couper les debuts).
## Micro que Godot ne sait pas lire (MicErrorWatch, ou muet) et aucun autre : Steam enregistre a
## sa place (SteamService.read_voice), le reste du chemin est le meme.
## Lecture : un AudioStreamPlayer par joueur distant, sur son propre bus "Voice <id>" ; le
## premier effet de ce bus est un AudioEffectPitchShift, que set_effect regle (voix
## d'extraterrestre du VPN, roue des evenements), avec un tremolo applique a la lecture. Chaque
## voix passe par un tampon de gigue (voice_jitter.gd), puis par le bus VOICES_BUS, dont le
## limiteur tient le volume des voix au-dessus de 100 %.
## Chat vocal desactive dans les Parametres : ni micro ouvert, ni envoi, ni lecture.
## Les bots et les instances sans fenetre n'ecoutent ni ne parlent.

## Un paquet de voix a recu de quelqu'un (pour un indicateur "il parle").
signal speaking(player_id: int)
## Un micro vient d'etre coupe ou rallume : le sien (touche toggle_mute, Parametres) ou celui
## d'un autre joueur (etat relaye par l'hote). Les icones micro barre (MicOffBadge) suivent.
signal mute_changed

const JitterScript := preload("res://scripts/audio/voice_jitter.gd")

## Action qui coupe et rallume le micro en partie (M par defaut, project.godot).
const TOGGLE_MUTE_ACTION := &"toggle_mute"

## Action a tenir pour parler, avec le reglage "Push to talk" (V par defaut).
const PUSH_TO_TALK_ACTION := &"push_to_talk"
## Secondes d'envoi en plus apres avoir lache la touche : on la lache souvent sur la derniere syllabe.
const PUSH_TO_TALK_TAIL := 0.2

## 24 kHz : la voix garde ses consonnes (jusqu'a 10 kHz) ; 16 kHz faisait telephone.
const RATE := 24000
const FRAME := 480  ## 20 ms a 24 kHz
## Paquet sur le reseau : numero de sequence (un octet), puis FRAME echantillons mu-law.
const PACKET_SIZE := FRAME + 1
## Paquets gardes pendant le silence et envoyes quand la parole commence : le premier
## paquet assez fort arrive deja en plein mot.
const PREROLL_FRAMES := 2
## Son du micro garde au plus apres une image lente (chargement), en secondes : au-dela, il
## deborderait le tampon de lecture des autres, et l'hote le prendrait pour du flood.
const MAX_BACKLOG := 0.5
## Secondes sans le moindre son d'un micro ouvert (le pilote rend du silence, pas rien, quand on
## se tait) : Godot ne le lit pas, ou il a ete debranche. On passe au suivant (celui du
## systeme, puis Steam). Large : un casque Bluetooth met un moment a basculer en mode micro.
const MIC_DEAD_AFTER := 5.0
## Volume (RMS, de 0 a 1) a partir duquel on considere que le joueur parle.
const VAD_THRESHOLD := 0.012
## Temps pendant lequel on continue d'envoyer apres la derniere syllabe, en secondes.
const VAD_HANG := 0.35
## Matelas de lecture (secondes) remis quand le tampon d'une voix est a sec : il absorbe les
## a-coups du reseau.
const PLAYBACK_BUFFER := 0.4
## Retard (secondes) au-dela duquel les paquets calmes (fins de phrase) sont jetes, et retard
## maximal, au-dela duquel tout paquet l'est : le retard d'une rafale se resorbe tout seul.
const TRIM_LATENCY := 0.5
const MAX_LATENCY := 0.8
## Taille du tampon de lecture d'une voix (secondes) : il ne peut pas etre vide pendant la
## lecture (clear_buffer echoue), d'ou les bornes ci-dessus.
const GENERATOR_LENGTH := 1.0
const VOICE_CHANNEL := 4
## Bus commun des voix (default_bus_layout.tres), avec un AudioEffectHardLimiter : au-dessus de
## 100 % (Profile.voice_volume), plusieurs voix fortes ne saturent pas.
const VOICES_BUS := &"Voices"
## Tremolo des voix filtrees : battements par seconde, et part du volume qui ondule.
const TREMOLO_RATE := 9.0
const TREMOLO_DEPTH := 0.7
## Volume (RMS) d'une voix forte : niveau 1 de speaking_level.
const LOUD_RMS := 0.15
## Duree (ms) pendant laquelle on garde le volume des paquets recus.
const LEVEL_HISTORY_MS := 1000
## --fake-voice : duree (s) d'un tour de parole simule, silence compris.
const FAKE_CYCLE := 4.0
## Delai (s) entre l'arret d'un micro illisible et l'essai du suivant : le thread audio finit
## le paquet en cours, dont les erreurs seraient mises sur le compte du nouveau.
const MIC_RETRY_DELAY := 0.3


## Godot (WASAPI) ne lit que les micros a 1 ou 2 canaux. Sur un autre (reseau de 4 micros des
## portables Intel), il ecrit une erreur par echantillon depuis le thread audio : tout le son
## du jeu craque et prend du retard. Rien ne l'annonce a l'avance : on guette cette erreur.
class MicErrorWatch extends Logger:
	var on_error: Callable
	var tripped := false

	# Appele depuis le thread audio, qui tient son verrou : ecrire les erreurs suivantes gelerait
	# le jeu plusieurs secondes. On les fait taire tout de suite, _drop_mic les retablit.
	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if not tripped and (code + rationale).contains("unsupported channel count in microphone"):
			tripped = true
			Engine.print_error_messages = false
			on_error.call_deferred()


var _mic_errors: MicErrorWatch
## Instance avec une fenetre (ni bot ni headless) : elle ecoute, parle et annonce son micro.
var _local_audio := false
## Pilote audio capable d'enregistrer (pas le pilote factice des fenetres de test).
var _can_capture := false
## Micro ouvert par AudioServer.set_input_device_active (par nous).
var _mic_active := false
## Secondes depuis le dernier son rendu par le micro ouvert (voir MIC_DEAD_AFTER).
var _mic_silent := 0.0
## Micro demande a AudioServer (AudioServer.input_device ne suit qu'un instant plus tard).
var _mic_device := "Default"
## Micros ecartes, par nom d'appareil -> true si Godot ne saura jamais les lire (MicErrorWatch),
## false s'ils se sont tus ou n'ont pas voulu s'ouvrir : un casque debranche puis rebranche resservira
## (retry_mics), au lieu de rester perdu jusqu'au prochain lancement du jeu.
var _unreadable_mics: Dictionary = {}
## Aucun micro lisible par Godot : c'est Steam qui enregistre, ou personne si Steam est absent.
var _steam_mic := false
var _no_mic := false
## Temps ecoule (s) depuis le dernier son rendu par Steam, qui se tait avec le joueur.
var _steam_idle := 0.0
## Filtres du micro, refaits quand le debit d'arrivee change (_send_frames) ; null : a refaire.
var _dsp: VoiceDsp
var _dsp_rate := 0.0
var _pending := PackedFloat32Array()
## Derniers paquets codes pendant le silence (PREROLL_FRAMES), du plus ancien au plus recent.
var _preroll: Array[PackedByteArray] = []
var _hang := 0.0
## Numero du prochain paquet envoye (un octet, qui boucle).
var _seq := 0
## id du joueur distant -> { "player": AudioStreamPlayer, "playback", "capacity", "bus": StringName,
## "jitter" (voice_jitter.gd), "tremolo", "last", "level_times", "level_values" }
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

## Touche push_to_talk tenue, et temps d'envoi restant (PUSH_TO_TALK_TAIL compris).
var _talk_held := false
var _talk_left := 0.0
## Essai du micro (Parametres) : on s'entend soi-meme, au menu comme en partie, et rien ne part.
var mic_test := false
## Volume du micro pendant l'essai, de 0 (-60 dB) a 1 (0 dB), et s'il passe le seuil de parole.
var mic_test_level := 0.0
var mic_test_heard := false
var _test_player: AudioStreamPlayer

static var _decode_table := PackedFloat32Array()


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
	_local_audio = true
	_can_capture = AudioServer.get_driver_name() != "Dummy"
	_mic_errors = MicErrorWatch.new()
	_mic_errors.on_error = _on_mic_unreadable
	OS.add_logger(_mic_errors)
	Net.players_changed.connect(_sync_players)
	# Le micro ne s'ouvre qu'en partie : au menu, Windows ne le montre plus comme ecoute, et un
	# casque Bluetooth garde sa bonne qualite de son.
	Net.session_started.connect(retry_mics)
	Net.session_ended.connect(func(_reason: String) -> void:
		_sync_players()
		_apply_enabled())
	Profile.changed.connect(_apply_enabled)
	_apply_enabled()


func _exit_tree() -> void:
	if _mic_errors != null:
		OS.remove_logger(_mic_errors)
	if _mic_active:
		AudioServer.set_input_device_active(false)


## Reglages de voix des Parametres (chat vocal actif, micro, volume des voix recues) et etat de
## la session. Rappele a chaque Profile.changed et a chaque debut ou fin de session : c'est lui
## seul qui ouvre le micro, toujours d'apres Profile.voice_enabled. Le gain est lu a chaque paquet.
func _apply_enabled() -> void:
	if not _local_audio:
		return
	var device := _usable_mic()
	if device != "" and _mic_device != device:
		# Ferme d'abord, rouvert plus bas : changer de micro ouvert renvoyait jusqu'a MAX_BACKLOG de
		# vieux son (Godot repart du debut de son tampon sans le dire a get_input_frames).
		_close_mic()
		_mic_device = device
		AudioServer.input_device = device
	for id: int in _remote:
		(_remote[id]["player"] as AudioStreamPlayer).volume_db = player_volume_db(id)
	var steam_mic: bool = device == "" and SteamService.available
	if steam_mic != _steam_mic:
		_steam_mic = steam_mic
		_reset_capture()
		if not steam_mic:
			SteamService.set_voice_recording(false)
	_no_mic = device == "" and not steam_mic
	_enabled = Profile.voice_enabled and not _no_mic
	var open := _enabled and device != "" and _can_capture and (Net.is_active() or mic_test)
	if open and not _mic_active:
		_open_mic()
	elif not open and _mic_active:
		_close_mic()
	if not Profile.voice_enabled:
		# Plus rien a entendre non plus : ce qui restait dans les tampons se tait tout de suite.
		for entry: Dictionary in _remote.values():
			(entry["player"] as AudioStreamPlayer).stop()
	_on_mic_off_changed()


## Micro que Godot doit ouvrir : celui des Parametres, sinon celui du systeme, sinon aucun (""),
## et Steam prend le relais. Jamais un autre de la liste : ce serait ouvrir un appareil que le joueur n'a pas choisi (Mixage stereo).
func _usable_mic() -> String:
	if Profile.mic_device in AudioServer.get_input_device_list() and is_mic_readable(Profile.mic_device):
		return Profile.mic_device
	return "Default" if is_mic_readable("Default") else ""


## Oublie les micros ecartes qui peuvent revenir, et rouvre le bon : debut de partie, micro choisi
## dans les Parametres.
func retry_mics() -> void:
	for device: String in _unreadable_mics.keys():
		if not _unreadable_mics[device]:
			_unreadable_mics.erase(device)
	_apply_enabled()


## Faux si ce micro est ecarte en ce moment.
func is_mic_readable(device: String) -> bool:
	return not _unreadable_mics.has(device)


## Faux si choisir ce micro ne servirait a rien (les Parametres le grisent). Celui du systeme
## passe par Steam quand Godot ne le lit pas.
func is_mic_usable(device: String) -> bool:
	return not _unreadable_mics.get(device, false) or (device == "Default" and SteamService.available)


func _open_mic() -> void:
	var err := AudioServer.set_input_device_active(true)
	if err != OK:
		AudioServer.set_input_device_active(false)  # sinon l'essai suivant passe pour deja ouvert
		_drop_mic("impossible a ouvrir (%s)" % error_string(err))
		return
	_mic_active = true
	_mic_silent = 0.0
	_reset_capture()


## Ferme l'appareil (Godot 4.7 et suivants : c'est AudioServer qui le tient ouvert).
func _close_mic() -> void:
	if _mic_active:
		AudioServer.set_input_device_active(false)
	_mic_active = false
	_reset_capture()


func _on_mic_unreadable() -> void:
	_drop_mic("illisible par Godot", true)


## Ecarte le micro en cours (`forever` : jusqu'a la fin du jeu, voir _unreadable_mics), le ferme, et
## essaie le suivant (celui du systeme, puis Steam) apres MIC_RETRY_DELAY.
func _drop_mic(reason: String, forever := false) -> void:
	_unreadable_mics[_mic_device] = forever
	_close_mic()
	print("[voice] micro %s, ignore : %s" % [reason, _mic_device])
	await get_tree().create_timer(MIC_RETRY_DELAY).timeout
	Engine.print_error_messages = true
	_mic_errors.tripped = false
	_apply_enabled()


## Repart de zero : phrase en cours, paquets d'avance et filtres (refaits au prochain son).
func _reset_capture() -> void:
	_hang = 0.0
	_level = 0.0
	_pending.clear()
	_preroll.clear()
	_dsp = null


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


func _process(delta: float) -> void:
	var open := _enabled and not muted and Net.is_active() and not mic_test and _may_talk(delta)
	if not open and _hang > 0.0 and not mic_test:
		_reset_capture()  # touche lachee : la phrase en cours est finie
	var frames := PackedVector2Array()
	var rate := float(RATE)
	if _steam_mic:
		SteamService.set_voice_recording(open or (mic_test and _enabled))
		# Lu meme ferme : Steam enregistre encore un instant, ce reste ne doit pas partir plus tard.
		frames = SteamService.read_voice(RATE)
	elif _mic_active:
		# Lu meme micro coupe (touche M) : le tampon se vide, rien de vieux ne part a la reprise.
		frames = _read_mic(delta)
		rate = AudioServer.get_input_mix_rate()
	if mic_test:
		_play_mic_test(frames, rate)
		return
	if not open:
		return
	if _steam_mic:
		_steam_idle = 0.0 if not frames.is_empty() else _steam_idle + delta
		if _steam_idle >= VAD_HANG:
			# Sans son, la boucle plus bas ne tourne plus : la fin de phrase se decide ici.
			_hang = 0.0
			_pending.clear()
			_preroll.clear()
	if frames.is_empty():
		return
	_send_frames(frames, rate)


## Tout ce que le micro a enregistre depuis la derniere image, a AudioServer.get_input_mix_rate.
func _read_mic(delta: float) -> PackedVector2Array:
	var available := AudioServer.get_input_frames_available()
	if available <= 0:
		_mic_silent += delta
		if _mic_silent >= MIC_DEAD_AFTER:
			_drop_mic("muet")
		return PackedVector2Array()
	_mic_silent = 0.0
	var frames := AudioServer.get_input_frames(available)
	var keep := int(AudioServer.get_input_mix_rate() * MAX_BACKLOG)
	if frames.size() > keep:
		# Image tres lente : on repart du son le plus recent, filtres remis a zero.
		frames = frames.slice(frames.size() - keep)
		_reset_capture()
	return frames


## Vrai si le reglage "Push to talk" laisse passer la voix en ce moment.
func _may_talk(delta: float) -> bool:
	if not Profile.push_to_talk:
		return true
	# Relue ici : fenetre quittee touche enfoncee, le relachement n'arrive jamais.
	_talk_held = _talk_held and Input.is_action_pressed(PUSH_TO_TALK_ACTION)
	_talk_left = PUSH_TO_TALK_TAIL if _talk_held else _talk_left - delta
	return _talk_left > 0.0


## Essai du micro : ouvre le micro choisi et le rejoue. Sans effet si le chat vocal est desactive.
func set_mic_test(on: bool) -> void:
	if on == mic_test or (on and not (_local_audio and Profile.voice_enabled)):
		return
	mic_test = on
	mic_test_level = 0.0
	mic_test_heard = false
	_reset_capture()
	if on:
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = RATE
		generator.buffer_length = 0.2
		_test_player = AudioStreamPlayer.new()
		_test_player.stream = generator
		_test_player.bus = VOICES_BUS
		add_child(_test_player)
		_test_player.play()
		retry_mics()
	else:
		_test_player.queue_free()
		_test_player = null
		_apply_enabled()


func _play_mic_test(frames: PackedVector2Array, rate: float) -> void:
	for chunk in _to_chunks(frames, rate):
		var rms := _rms(chunk)
		mic_test_level = clampf(inverse_lerp(-60.0, 0.0, linear_to_db(maxf(rms, 0.0001))), 0.0, 1.0)
		mic_test_heard = rms >= VAD_THRESHOLD
		var playback := _test_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if playback != null and playback.can_push_buffer(FRAME):
			var heard := PackedVector2Array()
			heard.resize(FRAME)
			for i in FRAME:
				heard[i] = Vector2(chunk[i], chunk[i])
			playback.push_buffer(heard)


## Son du micro (stereo, a `rate` Hz) -> morceaux de 20 ms filtres, a RATE.
func _to_chunks(frames: PackedVector2Array, rate: float) -> Array[PackedFloat32Array]:
	if _dsp == null or not is_equal_approx(rate, _dsp_rate):
		# Debit d'un autre micro, ou change en route (casque Bluetooth) : sinon la voix partirait
		# trop lente ou trop rapide, et le tampon des autres se viderait ou deborderait.
		_reset_capture()
		_dsp = VoiceDsp.new(rate, RATE)
		_dsp_rate = rate
	_pending.append_array(_dsp.process(frames, Profile.mic_gain))
	var chunks: Array[PackedFloat32Array] = []
	while _pending.size() >= FRAME:
		chunks.append(_pending.slice(0, FRAME))
		_pending = _pending.slice(FRAME)
	return chunks


## Son du micro -> paquets de 20 ms envoyes a l'hote quand on parle.
func _send_frames(frames: PackedVector2Array, rate: float) -> void:
	for chunk in _to_chunks(frames, rate):
		var rms := _rms(chunk)
		_level = _normalized_level(rms)
		var was_talking := _hang > 0.0
		if rms >= VAD_THRESHOLD:
			_hang = VAD_HANG
		elif _hang > 0.0:
			_hang -= float(FRAME) / RATE
		var coded := encode(chunk)
		if _hang <= 0.0:
			_preroll.append(coded)
			if _preroll.size() > PREROLL_FRAMES:
				_preroll.pop_front()
			continue
		if not was_talking:
			for early in _preroll:
				_send(early)
			_preroll.clear()
		_send(coded)


## Numerote le paquet au moment de l'envoi : les paquets d'avance (PREROLL_FRAMES) se suivent.
func _send(coded: PackedByteArray) -> void:
	_req_voice.rpc_id(1, make_packet(_seq, coded))
	_seq = (_seq + 1) & JitterScript.SEQ_MASK


static func make_packet(seq: int, coded: PackedByteArray) -> PackedByteArray:
	var packet := PackedByteArray([seq & JitterScript.SEQ_MASK])
	packet.append_array(coded)
	return packet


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
## au-dessus de sa tete. Celui d'un joueur distant suit le son qu'on entend : chaque volume est
## date du moment ou son paquet sort de la lecture (retard du tampon compris).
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
	var now := Time.get_ticks_msec()
	var times: PackedInt64Array = entry["level_times"]
	var values: PackedFloat32Array = entry["level_values"]
	var level := 0.0
	for i in times.size():
		if times[i] > now:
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


## Gain d'une voix recue pour Profile.voice_volume (1 = 100 %, jusqu'a Profile.MAX_VOICE_VOLUME) :
## au-dessus de 0 dB, c'est le limiteur de VOICES_BUS qui evite la saturation.
static func volume_db(volume: float) -> float:
	return linear_to_db(maxf(volume, 0.0001))


## Volume de la voix d'un joueur : reglage general, et celui choisi pour lui (menu pause).
func player_volume_db(id: int) -> float:
	return volume_db(Profile.voice_volume * Profile.player_volume(Net.voice_key(id)))


# --- Micro coupe -----------------------------------------------------------------

## Touche toggle_mute, partout en partie (lobby, recherche, exposes, vote). En _unhandled_input :
## un champ de texte qui a le clavier (chat, bloc-notes, recherche) garde sa lettre M.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(PUSH_TO_TALK_ACTION):
		_talk_held = true
	if Net.is_active() and event.is_action_pressed(TOGGLE_MUTE_ACTION) and not event.is_echo():
		toggle_mute()
		get_viewport().set_input_as_handled()


## Un bouton de souris parle meme au-dessus de l'interface, qui garderait le clic pour elle.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_action_pressed(PUSH_TO_TALK_ACTION):
		_talk_held = true


## Coupe ou rallume le micro tout de suite. Voix desactivee dans les Parametres : la touche la
## reactive, sinon elle ne ferait rien (le micro resterait coupe sous l'icone). Le reglage est
## alors enregistre, et l'interrupteur des Parametres suit (SettingsWindow).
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
		_reset_capture()
	_on_mic_off_changed()


## Vrai si le micro du joueur local n'envoie rien : coupe (touche), desactive (Parametres) ou
## aucun micro lisible.
func is_mic_off() -> bool:
	return muted or not Profile.voice_enabled or _no_mic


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
## Les bots et les instances sans fenetre n'ont pas de micro : ils n'annoncent rien.
func _send_mic_off() -> void:
	if not _local_audio or not Net.is_active():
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
			_remove_remote(id)
	if not Net.is_active():
		return
	for id: int in Net.players:
		if id == Net.local_id() or _remote.has(id) or bool(Net.players[id].get("bot", false)):
			continue
		_add_remote(id)


func _add_remote(id: int) -> void:
	var bus_name := StringName("Voice %d" % id)
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, bus_name)
	AudioServer.set_bus_send(bus, VOICES_BUS if AudioServer.get_bus_index(VOICES_BUS) >= 0 else &"Master")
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
	player.volume_db = player_volume_db(id)
	add_child(player)
	var jitter: RefCounted = JitterScript.new(FRAME, int(RATE * PLAYBACK_BUFFER), int(RATE * TRIM_LATENCY),
			int(RATE * MAX_LATENCY), VAD_THRESHOLD)
	# La lecture demarre au premier paquet (_play) : rien ne tourne pour un chat vocal coupe.
	_remote[id] = {"player": player, "bus": bus_name, "jitter": jitter}


func _remove_remote(id: int) -> void:
	var entry: Dictionary = _remote[id]
	(entry["player"] as Node).queue_free()
	AudioServer.remove_bus(AudioServer.get_bus_index(entry["bus"]))
	_remote.erase(id)


## (Re)lance la lecture d'une voix, sur un tampon neuf et vide.
static func _start_playback(entry: Dictionary) -> void:
	var player := entry["player"] as AudioStreamPlayer
	player.play()
	var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback
	entry["playback"] = playback
	# Godot arrondit le tampon a la puissance de 2 superieure : sa vraie taille se lit a vide.
	entry["capacity"] = playback.get_frames_available()


func _play(player_id: int, data: PackedByteArray) -> void:
	# Chat vocal desactive dans les Parametres : on n'entend plus personne non plus.
	if not Profile.voice_enabled:
		return
	var entry: Dictionary = _remote.get(player_id, {})
	if entry.is_empty():
		return
	var jitter: RefCounted = entry["jitter"]
	var now := Time.get_ticks_msec()
	var seq := int(data[0])
	if not jitter.is_new(seq, now):
		return
	if not (entry["player"] as AudioStreamPlayer).playing:
		_start_playback(entry)
	var playback := entry["playback"] as AudioStreamGeneratorPlayback
	var samples := decode(data.slice(1))
	var rms := _rms(samples)
	var queued: int = int(entry["capacity"]) - playback.get_frames_available()
	var out: PackedFloat32Array = jitter.take(seq, samples, rms, queued, now)
	entry["last"] = now
	speaking.emit(player_id)
	if out.size() >= samples.size():
		# Moment ou ce paquet sortira : apres ce qui attend deja, et le silence mis devant lui.
		_remember_level(entry, now + int(1000.0 * (queued + out.size() - samples.size()) / RATE), rms)
	# Tremolo : le volume ondule (voix d'extraterrestre).
	if entry.get("tremolo", false):
		var t: float = entry.get("tremolo_t", 0.0)
		for i in out.size():
			out[i] *= 1.0 - TREMOLO_DEPTH * 0.5 * (1.0 + sin(TAU * TREMOLO_RATE * t))
			t += 1.0 / RATE
		entry["tremolo_t"] = fmod(t, 1.0 / TREMOLO_RATE)
	var frames := PackedVector2Array()
	frames.resize(out.size())
	for i in out.size():
		frames[i] = Vector2(out[i], out[i])
	playback.push_buffer(frames)


## Garde le volume de chaque paquet recu pendant LEVEL_HISTORY_MS, date du moment ou il sera
## entendu (speaking_level le relit).
func _remember_level(entry: Dictionary, heard_at: int, rms: float) -> void:
	var times: PackedInt64Array = entry.get("level_times", PackedInt64Array())
	var values: PackedFloat32Array = entry.get("level_values", PackedFloat32Array())
	var old := 0
	while old < times.size() and heard_at - times[old] > LEVEL_HISTORY_MS:
		old += 1
	times = times.slice(old)
	values = values.slice(old)
	times.append(heard_at)
	values.append(_normalized_level(rms))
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
	if not multiplayer.is_server() or data.size() != PACKET_SIZE:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	# 50 paquets par seconde en temps normal (plus PREROLL_FRAMES d'un coup au debut d'une
	# phrase, ou MAX_BACKLOG apres une image lente) : au-dela du double, c'est du flood.
	if not Net.players.has(sender) or Game.is_flooding(sender, &"voice", 100):
		return
	Game.add_stat(sender, "voice")  # paquets de 20 ms : Chatterbox (BonusStars)
	for id: int in Net.players:
		if id == sender or not Game.can_hear(id, sender):  # mode equipes : salles privees
			continue
		if id == multiplayer.get_unique_id():
			_play(sender, data)
		else:
			_rpc_voice.rpc_id(id, sender, data)


@rpc("authority", "call_remote", "unreliable_ordered", VOICE_CHANNEL)
func _rpc_voice(player_id: int, data: PackedByteArray) -> void:
	if data.size() == PACKET_SIZE:  # l'hote aussi peut etre un inconnu (matchmaking)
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


## Les 256 valeurs sont calculees une fois : un pow par echantillon, pour chaque voix recue,
## pesait sur l'image (et une image lente fait arriver les paquets par rafales).
static func decode(data: PackedByteArray) -> PackedFloat32Array:
	if _decode_table.is_empty():
		var table := PackedFloat32Array()
		table.resize(256)
		for i in 256:
			var m := float(i) / 127.5 - 1.0
			table[i] = signf(m) * (pow(1.0 + _MU, absf(m)) - 1.0) / _MU
		_decode_table = table
	var out := PackedFloat32Array()
	out.resize(data.size())
	for i in data.size():
		out[i] = _decode_table[data[i]]
	return out
