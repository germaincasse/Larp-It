extends Node
## Profil local du joueur : pseudo, couleur preferee, chapeau equipe, emoji (tete de
## l'avatar), XP et niveau (qui debloquent les chapeaux, voir Cosmetics).
## Sauvegarde dans user://profile.cfg. Les bots et les instances lancees avec --name
## ne sauvegardent rien (plusieurs instances partagent le meme dossier user://).

signal changed

const SAVE_PATH := "user://profile.cfg"

## Langues proposees. La premiere est la langue par defaut.
const LANGUAGES: PackedStringArray = ["en", "fr", "zh_CN", "ru", "es", "pt_BR", "de", "ja", "pl", "ko"]

var player_name: String = ""
var color_index: int = -1  ## -1 = laisse l'hote choisir une couleur libre
var hat: String = ""
var emoji: String = Emojis.DEFAULT
## XP totale gagnee en fin de partie ; le niveau en decoule (Cosmetics.LEVEL_XP).
var xp: int = 0
## Langue du jeu (une de LANGUAGES, "en" par defaut). Regle les textes, et pour l'hote la
## langue des sujets et de la recherche (anglais s'il n'y a pas de sujets dans sa langue).
var language: String = "en"

# --- Parametres (fenetre des parametres du menu) ---
## Volume general (bus Master), de la musique et des effets sonores, de 0 (coupe) a 1.
var master_volume: float = 1.0
var music_volume: float = 0.8
var sfx_volume: float = 1.0
## Vitesse du regard a la souris : 1 = normale, 2 = deux fois plus vive.
var mouse_sensitivity: float = 1.0
var fullscreen: bool = false
## Synchro verticale (sans elle, plus d'images par seconde mais des dechirures possibles).
var vsync: bool = false
## Limite d'images par seconde, 0 = aucune (Engine.max_fps).
var max_fps: int = 0
## Champ de vision de la camera a la premiere personne, en degres.
var field_of_view: float = 70.0
## Compteur d'images par seconde en haut a gauche (autoload FpsCounter, F3).
var show_fps: bool = false
## Chat vocal : le micro est ouvert (voir l'autoload Voice).
var voice_enabled: bool = true
## Micro choisi (AudioServer.get_input_device_list), "Default" = celui du systeme.
var mic_device: String = "Default"
## Gain du micro avant envoi : 1 = tel quel.
var mic_gain: float = 1.0
## Volume des voix des autres joueurs, de 0 (coupe) a 1.
var voice_volume: float = 1.0
## Camera sans le balancement de la tete en marchant (mal des transports).
var reduced_bobbing: bool = false
## Chaine Twitch dont le chat s'affiche en jeu (autoload Twitch), "" = aucune.
var twitch_channel: String = ""
## Mode Twitch : la chaine est lue et partagee (sinon ignoree), et le chat vote (ChatVote).
var twitch_mode: bool = false
## Colonne de chat a l'ecran pendant les exposes (StreamOverlay).
var show_chat: bool = true
## Messages des spectateurs Twitch qui sortent d'eux dans la salle (ChatterCrowd).
var crowd_shouts: bool = true

var _read_only := false


func _ready() -> void:
	_load()
	_apply_audio()
	_apply_window()
	_apply_display()
	if Args.has("lang"):
		language = Args.get_str("lang")
	TranslationServer.set_locale(language)
	if Args.has("name"):
		player_name = Args.get_str("name")
		_read_only = true
	if Args.has("bot"):
		_read_only = true
		twitch_channel = ""  # les bots ne lisent pas le chat du streamer
		emoji = Emojis.random()
		if player_name.is_empty() or not Args.has("name"):
			player_name = "Bot %d" % (randi() % 900 + 100)
	# Avec Steam, le pseudo est toujours celui du compte (plus de champ dans le menu).
	if player_name.is_empty() or (SteamService.available and not Args.has("name")):
		player_name = _default_name()


func _default_name() -> String:
	if SteamService.available and not SteamService.persona_name.is_empty():
		return SteamService.persona_name
	var env_name := OS.get_environment("USERNAME")
	return env_name if not env_name.is_empty() else "Player"


func set_player_name(value: String) -> void:
	player_name = value.strip_edges().left(20)
	if player_name.is_empty():
		player_name = _default_name()
	save()


func set_look(new_color_index: int, new_hat: String) -> void:
	color_index = new_color_index
	hat = new_hat
	save()


func set_emoji(new_emoji: String) -> void:
	emoji = Emojis.valid(new_emoji)
	save()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_apply_audio()
	save()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_audio()
	save()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_audio()
	save()


func set_mouse_sensitivity(value: float) -> void:
	mouse_sensitivity = clampf(value, 0.2, 3.0)
	save()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_window()
	save()


func set_vsync(enabled: bool) -> void:
	vsync = enabled
	_apply_display()
	save()


func set_max_fps(value: int) -> void:
	max_fps = maxi(value, 0)
	_apply_display()
	save()


## Lu a chaque image par les cameras a la premiere personne (ItemEffects, CdiPhase).
func set_field_of_view(value: float) -> void:
	field_of_view = clampf(value, 50.0, 110.0)
	save()


## Lu par FpsCounter (signal changed, emis par save).
func set_show_fps(enabled: bool) -> void:
	show_fps = enabled
	save()


func set_voice_enabled(enabled: bool) -> void:
	voice_enabled = enabled
	save()
	changed.emit()


## Les reglages de voix sont appliques par Voice (signal changed, emis par save).
func set_mic_device(device: String) -> void:
	mic_device = device
	save()


func set_mic_gain(value: float) -> void:
	mic_gain = clampf(value, 0.0, 4.0)
	save()


func set_voice_volume(value: float) -> void:
	voice_volume = clampf(value, 0.0, 1.0)
	save()


func set_reduced_bobbing(enabled: bool) -> void:
	reduced_bobbing = enabled
	save()


func set_twitch_mode(enabled: bool) -> void:
	twitch_mode = enabled
	save()


## Chaine a lire et a partager : "" quand le mode Twitch est coupe.
func active_twitch_channel() -> String:
	return twitch_channel if twitch_mode else ""


func set_twitch_channel(channel: String) -> void:
	twitch_channel = channel.strip_edges().left(64)
	save()


func set_show_chat(enabled: bool) -> void:
	show_chat = enabled
	save()


func set_crowd_shouts(enabled: bool) -> void:
	crowd_shouts = enabled
	save()


## Regle le volume des bus "Music" et "Sfx" (default_bus_layout.tres).
func _apply_audio() -> void:
	for entry: Array in [[&"Master", master_volume], [&"Music", music_volume], [&"Sfx", sfx_volume]]:
		var bus := AudioServer.get_bus_index(entry[0])
		if bus < 0:
			continue
		var volume: float = entry[1]
		# A zero, on coupe le bus : linear_to_db(0) vaut moins l'infini.
		AudioServer.set_bus_mute(bus, volume <= 0.001)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.001)))


## Passe la fenetre en plein ecran ou la remet en fenetre. Les bots et les fenetres de
## test gardent leur taille.
func _apply_window() -> void:
	if DisplayServer.get_name() == "headless" or Args.has("bot") or Args.has("no-grab"):
		return
	var mode := DisplayServer.window_get_mode()
	var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen and not is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not fullscreen and is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = max_fps


func set_language(code: String) -> void:
	language = code if code in LANGUAGES else "en"
	TranslationServer.set_locale(language)
	save()


func level() -> int:
	return Cosmetics.level_for_xp(xp)


func owns_hat(hat_id: String) -> bool:
	return Cosmetics.hat_level(hat_id) <= level()


## Ajoute l'XP de fin de partie. Renvoie les chapeaux debloques par ce gain.
func add_xp(amount: int) -> Array[String]:
	var before := level()
	xp += maxi(amount, 0)
	save()
	return Cosmetics.hats_between(before, level())


func save() -> void:
	changed.emit()
	if _read_only:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "color_index", color_index)
	cfg.set_value("player", "hat", hat)
	cfg.set_value("player", "emoji", emoji)
	cfg.set_value("player", "xp", xp)
	cfg.set_value("player", "language", language)
	cfg.set_value("settings", "master_volume", master_volume)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("settings", "fullscreen", fullscreen)
	cfg.set_value("settings", "vsync", vsync)
	cfg.set_value("settings", "max_fps", max_fps)
	cfg.set_value("settings", "field_of_view", field_of_view)
	cfg.set_value("settings", "show_fps", show_fps)
	cfg.set_value("settings", "voice_enabled", voice_enabled)
	cfg.set_value("settings", "mic_device", mic_device)
	cfg.set_value("settings", "mic_gain", mic_gain)
	cfg.set_value("settings", "voice_volume", voice_volume)
	cfg.set_value("settings", "reduced_bobbing", reduced_bobbing)
	cfg.set_value("settings", "twitch_channel", twitch_channel)
	cfg.set_value("settings", "twitch_mode", twitch_mode)
	cfg.set_value("settings", "show_chat", show_chat)
	cfg.set_value("settings", "crowd_shouts", crowd_shouts)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("player", "name", ""))
	color_index = int(cfg.get_value("player", "color_index", -1))
	hat = str(cfg.get_value("player", "hat", ""))
	emoji = Emojis.valid(str(cfg.get_value("player", "emoji", Emojis.DEFAULT)))
	var saved_language := str(cfg.get_value("player", "language", "en"))
	language = saved_language if saved_language in LANGUAGES else "en"
	master_volume = clampf(float(cfg.get_value("settings", "master_volume", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("settings", "music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", sfx_volume)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(cfg.get_value("settings", "mouse_sensitivity", mouse_sensitivity)), 0.2, 3.0)
	fullscreen = bool(cfg.get_value("settings", "fullscreen", fullscreen))
	vsync = bool(cfg.get_value("settings", "vsync", vsync))
	max_fps = maxi(int(cfg.get_value("settings", "max_fps", max_fps)), 0)
	field_of_view = clampf(float(cfg.get_value("settings", "field_of_view", field_of_view)), 50.0, 110.0)
	show_fps = bool(cfg.get_value("settings", "show_fps", show_fps))
	voice_enabled = bool(cfg.get_value("settings", "voice_enabled", voice_enabled))
	mic_device = str(cfg.get_value("settings", "mic_device", mic_device))
	mic_gain = clampf(float(cfg.get_value("settings", "mic_gain", mic_gain)), 0.0, 4.0)
	voice_volume = clampf(float(cfg.get_value("settings", "voice_volume", voice_volume)), 0.0, 1.0)
	reduced_bobbing = bool(cfg.get_value("settings", "reduced_bobbing", reduced_bobbing))
	twitch_channel = str(cfg.get_value("settings", "twitch_channel", ""))
	# Ancien profil sans ce reglage : mode actif s'il avait deja une chaine.
	twitch_mode = bool(cfg.get_value("settings", "twitch_mode", not twitch_channel.is_empty()))
	show_chat = bool(cfg.get_value("settings", "show_chat", show_chat))
	crowd_shouts = bool(cfg.get_value("settings", "crowd_shouts", crowd_shouts))
	xp = maxi(int(cfg.get_value("player", "xp", 0)), 0)
	# Ancien profil (chapeaux gagnes au hasard) : un chapeau pas encore debloque est retire.
	if not owns_hat(hat):
		hat = ""
