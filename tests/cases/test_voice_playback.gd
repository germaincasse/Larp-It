extends "res://tests/test_case.gd"
## autoloads/voice.gd : tampon de lecture d'une voix distante (matelas, retard borne, doublons),
## chat vocal desactive (rien n'est joue), volume au-dessus de 100 % et son limiteur, micro que
## Godot ne sait pas lire.
## Profile est l'autoload du jeu (profil reel de user://) : on n'y appelle aucun set_*, qui
## enregistrerait ; on change ses champs et on les remet.

const ProfileScript := preload("res://autoloads/profile.gd")
const ID := 424242


func _queued(entry: Dictionary) -> int:
	return int(entry["capacity"]) - (entry["playback"] as AudioStreamGeneratorPlayback).get_frames_available()


## Paquet de 20 ms : un sinus assez fort pour passer pour de la parole, ou presque rien.
func _packet(voice: Node, seq: int, loud: bool) -> PackedByteArray:
	var samples := PackedFloat32Array()
	samples.resize(voice.FRAME)
	for i in samples.size():
		samples[i] = (0.3 if loud else 0.0005) * sin(TAU * 440.0 * i / voice.RATE)
	return voice.make_packet(seq, voice.encode(samples))


## Joueur distant de test, chat vocal actif ; rend l'etat d'avant pour _end.
func _begin(voice: Node) -> bool:
	var profile := autoload("Profile")
	var was_enabled: bool = profile.voice_enabled
	profile.voice_enabled = true
	voice._add_remote(ID)
	return was_enabled


func _end(voice: Node, was_enabled: bool) -> void:
	autoload("Profile").voice_enabled = was_enabled
	if voice._remote.has(ID):
		voice._remove_remote(ID)
	# Le lecteur part en queue_free, et le thread audio lache sa lecture au tour suivant : un
	# instant, sinon ils fuient si la suite s'arrete juste apres.
	await (Engine.get_main_loop() as SceneTree).create_timer(0.05).timeout


## Une rafale apres un a-coup du reseau : un matelas, tous les paquets jusqu'a MAX_LATENCY, puis
## plus rien (le retard ne grandit pas).
func test_burst_is_cushioned_then_bounded() -> void:
	var voice := autoload("Voice")
	var was := _begin(voice)
	var entry: Dictionary = voice._remote[ID]
	# La lecture avance pendant le test : marge de 100 ms.
	var margin: int = voice.RATE / 10
	voice._play(ID, _packet(voice, 0, true))
	near(_queued(entry), voice.RATE * voice.PLAYBACK_BUFFER + voice.FRAME, margin, "matelas puis premier paquet")
	for i in 100:
		voice._play(ID, _packet(voice, (i + 1) & 0xFF, true))
	near(_queued(entry), voice.RATE * voice.MAX_LATENCY, margin, "retard apres une rafale de 2 s")
	await _end(voice, was)


## Au-dessus de TRIM_LATENCY, les paquets calmes (fins de phrase) sont jetes : le retard d'une
## rafale revient vers le matelas sans couper de mot.
func test_quiet_packets_bring_latency_back() -> void:
	var voice := autoload("Voice")
	var was := _begin(voice)
	var entry: Dictionary = voice._remote[ID]
	var margin: int = voice.RATE / 10
	var seq := 0
	while seq < 60:
		voice._play(ID, _packet(voice, seq, true))
		seq += 1
	var before := _queued(entry)
	ok(before > voice.RATE * voice.TRIM_LATENCY, "rafale au-dessus de la cible (%d images)" % before)
	for i in 20:
		voice._play(ID, _packet(voice, seq, false))
		seq += 1
	ok(_queued(entry) <= before + margin, "les paquets calmes ne s'ajoutent pas au retard")
	await _end(voice, was)


## Un paquet recu deux fois n'est joue qu'une fois, un paquet en retard ne l'est pas.
func test_duplicate_and_late_packets_are_not_played() -> void:
	var voice := autoload("Voice")
	var was := _begin(voice)
	var entry: Dictionary = voice._remote[ID]
	voice._play(ID, _packet(voice, 7, true))
	var after_first := _queued(entry)
	# "last" ne bouge que pour un paquet pris : la lecture, elle, avance pendant le test.
	entry["last"] = 0
	voice._play(ID, _packet(voice, 7, true))
	voice._play(ID, _packet(voice, 6, true))
	eq(int(entry["last"]), 0, "doublon et paquet en retard jetes")
	ok(_queued(entry) <= after_first, "rien d'ajoute au tampon")
	voice._play(ID, _packet(voice, 8, true))
	ok(int(entry["last"]) > 0, "le suivant est joue")
	await _end(voice, was)


## Chat vocal desactive dans les Parametres : plus rien n'est joue, et ce qui attendait se tait.
func test_disabled_voice_chat_plays_nothing() -> void:
	var voice := autoload("Voice")
	var was := _begin(voice)
	var entry: Dictionary = voice._remote[ID]
	var player := entry["player"] as AudioStreamPlayer
	voice._play(ID, _packet(voice, 0, true))
	ok(player.playing, "voix jouee, chat vocal actif")
	var profile := autoload("Profile")
	profile.voice_enabled = false
	# _apply_enabled ne tourne que dans une fenetre : on fait comme si, sans micro a ouvrir.
	var had_audio: bool = voice._local_audio
	var could_capture: bool = voice._can_capture
	voice._local_audio = true
	voice._can_capture = false
	voice._apply_enabled()
	ok(not player.playing, "ce qui attendait se tait")
	voice._play(ID, _packet(voice, 1, true))
	ok(not player.playing, "plus rien n'est joue")
	ok(voice.is_mic_off(), "micro affiche coupe")
	ok(not voice._mic_active, "micro ferme")
	profile.voice_enabled = true
	voice._play(ID, _packet(voice, 2, true))
	ok(player.playing, "rallume : la voix reprend")
	voice._apply_enabled()
	voice._local_audio = had_audio
	voice._can_capture = could_capture
	await _end(voice, was)


## Voix au-dessus de 100 % : gain en dB, et chaque voix passe par le bus au limiteur.
func test_voice_volume_above_100_percent() -> void:
	var voice := autoload("Voice")
	near(voice.volume_db(1.0), 0.0, 0.001, "100 % : 0 dB")
	near(voice.volume_db(2.0), 6.02, 0.01, "200 % : +6 dB")
	ok(voice.volume_db(0.0) <= -60.0, "0 % : inaudible")
	var p: Node = ProfileScript.new()
	p._read_only = true
	eq(p.MAX_VOICE_VOLUME, 2.0, "jusqu'a 200 %")
	p.set_voice_volume(1.5)
	eq(p.voice_volume, 1.5, "150 % garde tel quel")
	p.set_voice_volume(5.0)
	eq(p.voice_volume, p.MAX_VOICE_VOLUME, "borne haute")
	p.set_voice_volume(-1.0)
	eq(p.voice_volume, 0.0, "borne basse")
	p.free()
	var bus := AudioServer.get_bus_index(voice.VOICES_BUS)
	ok(bus >= 0, "bus %s dans default_bus_layout.tres" % voice.VOICES_BUS)
	if bus < 0:
		return
	var limiter := AudioServer.get_bus_effect(bus, 0) as AudioEffectHardLimiter
	ok(limiter != null and AudioServer.is_bus_effect_enabled(bus, 0), "limiteur actif sur le bus des voix")
	ok(limiter != null and limiter.ceiling_db < 0.0, "plafond sous 0 dB")
	var was := _begin(voice)
	var voice_bus := AudioServer.get_bus_index(voice._remote[ID]["bus"])
	eq(AudioServer.get_bus_send(voice_bus), voice.VOICES_BUS, "la voix d'un joueur passe par le limiteur")
	ok(voice_bus > bus, "bus du joueur apres celui des voix (sinon Godot l'envoie au Master)")
	await _end(voice, was)


## La table de decodage rend les memes valeurs que la formule mu-law, et un aller-retour garde
## le signal.
func test_mulaw_round_trip() -> void:
	var voice := autoload("Voice")
	var all := PackedByteArray()
	for i in 256:
		all.append(i)
	var decoded: PackedFloat32Array = voice.decode(all)
	var worst := 0.0
	for i in 256:
		var m := float(i) / 127.5 - 1.0
		worst = maxf(worst, absf(decoded[i] - signf(m) * (pow(256.0, absf(m)) - 1.0) / 255.0))
	ok(worst < 1e-6, "table = formule (ecart %f)" % worst)
	var samples := PackedFloat32Array([0.0, 0.01, -0.01, 0.1, -0.1, 0.5, -0.5, 0.99, -0.99])
	var back: PackedFloat32Array = voice.decode(voice.encode(samples))
	for i in samples.size():
		near(back[i], samples[i], maxf(absf(samples[i]) * 0.04, 0.0005), "aller-retour de %f" % samples[i])


func test_unreadable_mic_falls_back_to_system_then_none() -> void:
	var voice := autoload("Voice")
	eq(voice._usable_mic(), "Default", "micro du systeme par defaut")
	voice._unreadable_mics["Default"] = true
	eq(voice._usable_mic(), "", "aucun micro lisible")
	ok(not voice.is_mic_usable("Default"), "grise dans les Parametres sans Steam")
	voice._no_mic = true
	ok(voice.is_mic_off(), "micro affiche coupe")
	voice._no_mic = false
	voice._unreadable_mics.clear()


## Un casque debranche puis rebranche resservait seulement au prochain lancement du jeu.
func test_silent_mic_comes_back_but_unreadable_one_does_not() -> void:
	var voice := autoload("Voice")
	voice._unreadable_mics = {"Casque": false, "Reseau de micros": true}
	ok(not voice.is_mic_readable("Casque"), "ecarte sur le moment")
	ok(voice.is_mic_usable("Casque"), "mais on peut le rechoisir")
	ok(not voice.is_mic_usable("Reseau de micros"), "illisible : grise")
	voice.retry_mics()
	eq(voice._unreadable_mics, {"Reseau de micros": true}, "nouvel essai du casque seulement")
	voice._unreadable_mics.clear()


## Un gain de 0 rendait muet un micro affiche allume.
func test_zero_mic_gain_is_repaired() -> void:
	var p: Node = ProfileScript.new()
	p._read_only = true
	p.set_mic_gain(0.0)
	eq(p.mic_gain, p.MIN_MIC_GAIN, "le curseur ne descend pas a 0")
	p.free()


## GodotSteam rend un tampon plus grand que le son : le reste ne doit pas etre joue.
func test_steam_sound_is_cut_to_its_real_size() -> void:
	var data := PackedByteArray([0, 64, 0, 192, 255, 127, 255, 127])
	var frames: PackedVector2Array = autoload("SteamService").pcm16_to_frames(data, 4)
	eq(frames, PackedVector2Array([Vector2(0.5, 0.5), Vector2(-0.5, -0.5)]), "deux echantillons utiles")


func test_watch_reacts_once_to_the_wasapi_error() -> void:
	var voice := autoload("Voice")
	var watch = voice.MicErrorWatch.new()
	watch.on_error = func() -> void: pass
	watch._log_error("", "", 0, "autre erreur", "", false, 0, [] as Array[ScriptBacktrace])
	ok(not watch.tripped, "une autre erreur ne compte pas")
	watch._log_error("", "", 0, "WASAPI: unsupported channel count in microphone!", "", false, 0, [] as Array[ScriptBacktrace])
	var silenced := not Engine.print_error_messages
	Engine.print_error_messages = true
	ok(watch.tripped and silenced, "erreur de canaux reconnue, les suivantes sont tues")
