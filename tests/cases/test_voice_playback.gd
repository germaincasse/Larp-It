extends "res://tests/test_case.gd"
## autoloads/voice.gd : tampon de lecture d'une voix distante (matelas, retard borne) et micro
## que Godot ne sait pas lire.

const ID := 424242


func _queued(entry: Dictionary) -> int:
	return int(entry["capacity"]) - (entry["playback"] as AudioStreamGeneratorPlayback).get_frames_available()


## Une rafale apres un a-coup du reseau : un matelas, tous les paquets jusqu'a MAX_LATENCY, puis
## plus rien (le retard ne grandit pas).
func test_burst_is_cushioned_then_bounded() -> void:
	var voice := autoload("Voice")
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = voice.RATE
	generator.buffer_length = voice.GENERATOR_LENGTH
	var player := AudioStreamPlayer.new()
	player.stream = generator
	voice.add_child(player)
	player.play()
	var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback
	var entry := {"player": player, "playback": playback, "capacity": playback.get_frames_available()}
	voice._remote[ID] = entry
	var packet := PackedByteArray()
	packet.resize(voice.FRAME)
	packet.fill(128)
	# La lecture avance pendant le test : marge de 100 ms.
	var margin: int = voice.RATE / 10
	voice._play(ID, packet)
	near(_queued(entry), voice.RATE * voice.PLAYBACK_BUFFER + voice.FRAME, margin, "matelas puis premier paquet")
	for i in 100:
		voice._play(ID, packet)
	near(_queued(entry), voice.RATE * voice.MAX_LATENCY, margin, "retard apres une rafale de 2 s")
	voice._remote.erase(ID)
	player.queue_free()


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
