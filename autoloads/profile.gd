extends Node
## Profil local du joueur : pseudo, couleur preferee, chapeau equipe, emoji (tete de
## l'avatar), XP et niveau (qui debloquent les chapeaux, voir Cosmetics).
## Sauvegarde dans user://profile.cfg. Les bots et les instances lancees avec --name
## ne sauvegardent rien (plusieurs instances partagent le meme dossier user://).

signal changed
## Une touche vient d'etre reattribuee (ou remise par defaut), ou le joueur a change de
## disposition de clavier : les rappels de touches a l'ecran (TalkHud.key_label) sont a refaire.
signal bindings_changed

const SAVE_PATH := "user://profile.cfg"

## Actions que le joueur peut reattribuer (touche du clavier ou bouton de la souris), dans
## l'ordre de la page "Controls". Les autres (Echap, chiffres des feutres, dessin) gardent
## celles du projet.
## "grab" (clic gauche : prendre, lacher, buzzer, s'asseoir) et "throw" (clic droit) ont
## remplace "interact" (E) et "talk_throw" (clic gauche) le 2026-12-01 : une ancienne touche
## gardee pour elles dans un profil est ignoree (read_bindings), le nouveau defaut s'applique.
const REBINDABLE_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"grab", &"throw",
	&"aim", &"talk_sit", &"radial_menu", &"talk_phone", &"talk_phone_turn", &"talk_question", &"talk_clear",
	&"talk_prev_slide", &"talk_next_slide", &"leaderboard", &"push_to_talk", &"toggle_mute", &"chat_open",
]
## Actions qui ne servent jamais en meme temps : elles peuvent partager une touche (C pour
## s'asseoir dans la salle, C pour effacer le tableau sur scene). Absente = sert partout.
const _ACTION_CONTEXTS: Dictionary = {
	&"talk_sit": &"walk", &"talk_clear": &"speaker", &"talk_end": &"speaker",
	&"talk_prev_slide": &"speaker", &"talk_next_slide": &"speaker",
}
## Actions qui partagent volontairement un bouton (code de event_code), la scene tranche selon
## ce qu'on fait : l'orateur dessine au clic gauche sauf quand il vise ou tient le logo (grab),
## et le clic droit sort le telephone de l'orateur, qui n'a rien a lancer (throw). Seulement ce
## bouton-la : lancer sur F (le telephone) reste refuse.
const _SHARED_BINDINGS: Array = [[&"grab", &"talk_draw", -1], [&"throw", &"talk_phone", -2]]
## Boutons de la souris qu'on peut lier a une action (pas la molette : elle defile les listes).
const _BINDABLE_MOUSE_BUTTONS: Array[MouseButton] = [
	MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2,
]

## Langues proposees. La premiere est la langue par defaut.
const LANGUAGES: PackedStringArray = ["en", "fr", "zh_CN", "ru", "es", "pt_BR", "de", "ja", "pl", "ko"]

## Palette d'origine (8 couleurs), dans son ordre : les tout premiers profils gardaient un
## numero dedans ("color_index") au lieu d'une couleur.
const _OLD_PALETTE: Array[Color] = [
	Color("ff4d4d"), Color("4d8dff"), Color("4dd964"), Color("ffcc33"),
	Color("b266ff"), Color("ff8a3d"), Color("33d6d6"), Color("ff6fb5"),
]

var player_name: String = ""
## Couleur preferee, toujours une de Net.PLAYER_COLORS ; transparente (alpha 0) = laisse l'hote
## choisir une couleur libre. Gardee en Color (pas en index) dans le fichier : si la palette est
## reordonnee, le joueur retrouve sa teinte. L'hote en donne une autre si elle est deja prise.
var color: Color = Color.TRANSPARENT
var hat: String = ""
var emoji: String = Emojis.DEFAULT
## XP totale gagnee en fin de partie ; le niveau en decoule (Cosmetics.LEVEL_XP).
var xp: int = 0
## Langue du jeu (une de LANGUAGES, "en" par defaut). Regle les textes, et pour l'hote la
## langue des sujets et de la recherche (anglais s'il n'y a pas de sujets dans sa langue).
var language: String = "en"
## Langue des salons qu'on heberge (une de LANGUAGES), modifiable par l'hote dans le lobby et
## gardee pour la fois suivante. "" = jamais choisie : on prend la langue du jeu.
var host_lang: String = ""
## Langues affichees dans la liste des salons publics (plusieurs possibles), vide = toutes.
## Sert aussi de filtre a la partie rapide.
var lobby_filter: PackedStringArray = []

# --- Parametres (fenetre des parametres du menu) ---
## Volume general (bus Master), de la musique et des effets sonores, de 0 (coupe) a 1.
var master_volume: float = 1.0
var music_volume: float = 0.8
var sfx_volume: float = 1.0
## Vitesse du regard a la souris : 1 = normale, 2 = deux fois plus vive.
var mouse_sensitivity: float = 1.0
## Plein ecran sans bordure (WINDOW_MODE_FULLSCREEN, pas exclusif) : Alt+Tab reste immediat.
var fullscreen: bool = true
## Synchro verticale (sans elle, plus d'images par seconde mais des dechirures possibles).
var vsync: bool = false
## Limite d'images par seconde, 0 = aucune (Engine.max_fps).
var max_fps: int = 0
## Qualite graphique (autoload Graphics) : GRAPHICS_AUTO, ou 0 Low, 1 Medium, 2 High.
const GRAPHICS_AUTO := -1
var graphics: int = GRAPHICS_AUTO
## Niveau trouve par Auto sur ce PC : part de High, baisse quand le jeu rame.
var auto_graphics: int = 2
## Champ de vision de la camera a la premiere personne, en degres.
var field_of_view: float = 70.0
## Compteur d'images par seconde en haut a gauche (autoload FpsCounter, F3).
var show_fps: bool = false
## Curseur du systeme au lieu des curseurs du jeu : repli si les curseurs du jeu visent mal
## (Proton, Linux, ecrans a grande echelle). Playtest 2026-12.
var system_cursor: bool = false
var dark_mode: bool = false
## Chat vocal : le micro est ouvert (voir l'autoload Voice).
var voice_enabled: bool = true
## Micro choisi (AudioServer.get_input_device_list), "Default" = celui du systeme.
var mic_device: String = "Default"
## Gain du micro avant envoi : 1 = tel quel. Jamais 0 : le micro restait muet alors que le jeu
## l'affichait allume (pour le couper, il y a la touche toggle_mute).
var mic_gain: float = 1.0
const MIN_MIC_GAIN := 0.25
const MAX_MIC_GAIN := 4.0
## Volume des voix des autres joueurs, de 0 (coupe) a MAX_VOICE_VOLUME (1 = tel quel).
var voice_volume: float = 1.0
## Retour du test du 2026-12-18 : certains joueurs s'entendaient trop peu. Jusqu'a 200 % (+6 dB),
## le limiteur du bus des voix (Voice.VOICES_BUS) evite la saturation.
const MAX_VOICE_VOLUME := 2.0
## Le micro n'envoie que tant que la touche push_to_talk est tenue (Voice).
var push_to_talk: bool = false
## Volume choisi pour un joueur precis (Net.voice_key -> 0 a MAX_VOICE_VOLUME) ; absent = 1.
var player_volumes: Dictionary = {}
## Taille des textes de l'interface (autoload TextSize), une de TEXT_SIZES.
const TEXT_SIZES: PackedFloat32Array = [1.0, 1.15, 1.3]
var text_size: float = 1.0
## Chaine Twitch dont le chat s'affiche en jeu (autoload Twitch), "" = aucune.
var twitch_channel: String = ""
## Mode Twitch : la chaine est lue et partagee (sinon ignoree), et le chat vote (ChatVote).
var twitch_mode: bool = false
## Colonne de chat a l'ecran pendant les exposes (StreamOverlay).
var show_chat: bool = true
## Messages des spectateurs Twitch qui sortent d'eux dans la salle (ChatterCrowd).
var crowd_shouts: bool = true
## Touches reattribuees : action -> code (voir event_code : physical_keycode d'une touche, ou
## moins le numero d'un bouton de souris). Seules celles qui different du projet y sont ; la
## touche principale (premier evenement de l'action) est remplacee, les fleches restent.
var key_bindings: Dictionary = {}

var _read_only := false
## Disposition de clavier vue au dernier controle (voir _watch_keyboard_layout).
var _keyboard_layout := -1


func _ready() -> void:
	_load()
	_apply_bindings()
	_watch_keyboard_layout()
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
		color = Color.TRANSPARENT  # pas celle du profil partage : l'hote leur donne des couleurs bien distinctes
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


## `index` dans Net.PLAYER_COLORS, -1 pour n'en preferer aucune.
func set_color_index(index: int) -> void:
	color = Net.PLAYER_COLORS[index] if Net.is_palette_index(index) else Color.TRANSPARENT
	save()


## Index de la couleur preferee dans Net.PLAYER_COLORS, -1 si aucune.
func color_index() -> int:
	return Net.PLAYER_COLORS.find(color) if color.a > 0.0 else -1


## Couleur a montrer hors partie (apercus du menu) : la couleur choisie, sinon la premiere
## de la palette (celle que l'hote donnerait au premier arrivant).
func look_color() -> Color:
	return color if color.a > 0.0 else Net.PLAYER_COLORS[0]


func set_hat(new_hat: String) -> void:
	hat = new_hat
	save()


## Langue des salons qu'on heberge : celle choisie la derniere fois, sinon celle du jeu.
func host_language() -> String:
	return host_lang if host_lang in LANGUAGES else language


func set_host_lang(code: String) -> void:
	if code in LANGUAGES:
		host_lang = code
		save()


func set_lobby_filter(codes: PackedStringArray) -> void:
	var kept: PackedStringArray = []
	for code in codes:
		if code in LANGUAGES and code not in kept:
			kept.append(code)
	lobby_filter = kept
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


## Applique par Graphics (signal changed, emis par save). Rechoisir Auto refait la mesure.
func set_graphics(value: int) -> void:
	graphics = clampi(value, GRAPHICS_AUTO, 2)
	auto_graphics = 2
	save()


func lower_auto_graphics() -> void:
	auto_graphics = maxi(auto_graphics - 1, 0)
	save()


func graphics_level() -> int:
	return auto_graphics if graphics == GRAPHICS_AUTO else graphics


## Lu a chaque image par les cameras a la premiere personne (ItemEffects, CdiPhase).
func set_field_of_view(value: float) -> void:
	field_of_view = clampf(value, 50.0, 110.0)
	save()


## Lu par FpsCounter (signal changed, emis par save).
func set_show_fps(enabled: bool) -> void:
	show_fps = enabled
	save()


## Lu par Main (signal changed, emis par save).
func set_system_cursor(enabled: bool) -> void:
	system_cursor = enabled
	save()


## Applique par DarkMode (signal changed, emis par save).
func set_dark_mode(enabled: bool) -> void:
	dark_mode = enabled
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
	mic_gain = clampf(value, MIN_MIC_GAIN, MAX_MIC_GAIN)
	save()


func set_voice_volume(value: float) -> void:
	voice_volume = clampf(value, 0.0, MAX_VOICE_VOLUME)
	save()


func set_push_to_talk(enabled: bool) -> void:
	push_to_talk = enabled
	save()


func player_volume(key: String) -> float:
	return player_volumes.get(key, 1.0)


## Garde d'une partie a l'autre ; a 100 %, le joueur sort de la liste.
func set_player_volume(key: String, value: float) -> void:
	if is_equal_approx(value, 1.0):
		player_volumes.erase(key)
	else:
		player_volumes[key] = clampf(value, 0.0, MAX_VOICE_VOLUME)
	save()


## Applique par TextSize (signal changed, emis par save).
func set_text_size(value: float) -> void:
	text_size = clampf(value, TEXT_SIZES[0], TEXT_SIZES[-1])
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


## Code d'un evenement dans les reglages : le physical_keycode d'une touche du clavier (positif),
## ou moins le numero d'un bouton de souris (-1 gauche, -2 droit, -3 milieu). 0 : ni l'un ni
## l'autre. Un seul entier par touche : le profil les range tels quels dans [bindings].
static func event_code(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key != null:
		return key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	var button := event as InputEventMouseButton
	if button != null and button.button_index in _BINDABLE_MOUSE_BUTTONS:
		return -int(button.button_index)
	return 0


## Vrai si `code` designe une touche ou un bouton de souris qu'on peut lier a une action.
static func is_bindable_code(code: int) -> bool:
	return code > 0 or (code < 0 and -code in _BINDABLE_MOUSE_BUTTONS)


## Evenement d'action pour un code (event_code). Device -1 (tous) : depuis Godot 4.7, clavier
## et souris ont leur propre numero de device, un evenement neuf (device 0) ne matcherait pas.
static func event_for_code(code: int) -> InputEvent:
	var event: InputEvent
	if code < 0:
		var button := InputEventMouseButton.new()
		button.button_index = -code as MouseButton
		event = button
	else:
		var key := InputEventKey.new()
		key.physical_keycode = code as Key
		event = key
	event.device = -1
	return event


## Touche du projet (project.godot) pour une action : le code (event_code) de son premier
## evenement, 0 si elle n'en a pas.
func default_key(action: StringName) -> int:
	var events := _project_events(action)
	return event_code(events[0]) if not events.is_empty() else 0


## Touche actuelle d'une action : celle choisie par le joueur, sinon celle du projet.
func bound_key(action: StringName) -> int:
	if key_bindings.has(action):
		return key_bindings[action]
	return default_key(action)


## Action qui utilise deja cette touche au meme moment que `action`, &"" si aucune.
## Les fleches et touches secondaires comptent : elles restent liees a leur action.
func key_conflict(action: StringName, code: int) -> StringName:
	for other: StringName in InputMap.get_actions():
		if other == action or String(other).begins_with("ui_") or not _contexts_overlap(action, other):
			continue
		if _shared(action, other, code):
			continue
		for event in InputMap.action_get_events(other):
			if event_code(event) == code:
				return other
	return &""


## Lie la touche (ou le bouton de souris) a l'action. Une touche deja prise est refusee :
## renvoie l'action qui la tient (rien n'est change), ou &"" si c'est fait.
func set_key_binding(action: StringName, code: int) -> StringName:
	if action not in REBINDABLE_ACTIONS or not is_bindable_code(code):
		return &""
	var other := key_conflict(action, code)
	if other != &"":
		return other
	if code == default_key(action):
		key_bindings.erase(action)
	else:
		key_bindings[action] = code
	_apply_bindings()
	save()
	return &""


func reset_key_bindings() -> void:
	key_bindings.clear()
	_apply_bindings()
	save()


## Remet les evenements du projet sur chaque action reattribuable, en remplacant le premier
## (la touche principale, celle des rappels a l'ecran) par celle du joueur. Les evenements du
## projet ne sont jamais modifies.
func _apply_bindings() -> void:
	for action in REBINDABLE_ACTIONS:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		var events := _project_events(action)
		for i in events.size():
			var event: InputEvent = events[i]
			if i == 0 and key_bindings.has(action):
				event = event_for_code(key_bindings[action])
			InputMap.action_add_event(action, event)
	bindings_changed.emit()


## Les touches sont liees a leur position : leur lettre a l'ecran depend de la disposition du
## clavier (Z en AZERTY, W en QWERTY). Godot ne signale pas un changement de disposition en
## cours de partie (Alt+Maj, autre clavier branche), on la relit chaque seconde.
func _watch_keyboard_layout() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_keyboard_layout = DisplayServer.keyboard_get_current_layout()
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.timeout.connect(func() -> void:
		var layout := DisplayServer.keyboard_get_current_layout()
		if layout != _keyboard_layout:
			_keyboard_layout = layout
			bindings_changed.emit())
	add_child(timer)


func _project_events(action: StringName) -> Array:
	var setting: Variant = ProjectSettings.get_setting("input/" + String(action))
	return (setting as Dictionary).get("events", []) if setting is Dictionary else []


func _contexts_overlap(a: StringName, b: StringName) -> bool:
	var context_a: StringName = _ACTION_CONTEXTS.get(a, &"")
	var context_b: StringName = _ACTION_CONTEXTS.get(b, &"")
	return context_a == &"" or context_b == &"" or context_a == context_b


func _shared(a: StringName, b: StringName, code: int) -> bool:
	return _SHARED_BINDINGS.any(func(shared: Array) -> bool:
		return a in shared and b in shared and code == shared[2])


## Ecrit les touches reattribuees dans le profil (section a part, une ligne par action).
func write_bindings(cfg: ConfigFile) -> void:
	for action: StringName in key_bindings:
		cfg.set_value("bindings", String(action), int(key_bindings[action]))


## Relit les touches du profil ; une action inconnue ou une touche vide est ignoree. Les
## anciennes actions (interact, talk_throw) tombent ici : leur touche ne passe pas aux
## nouvelles, qui gardent leur defaut (clic gauche, clic droit), et la prochaine sauvegarde
## (write_bindings, fichier reecrit en entier) les retire du profil.
## Une touche gardee qui tient deja le premier evenement d'une autre action (son defaut a pu
## changer depuis) est ignoree aussi : deux actions ne partagent jamais une touche par accident.
func read_bindings(cfg: ConfigFile) -> void:
	key_bindings.clear()
	if not cfg.has_section("bindings"):
		return
	for entry in cfg.get_section_keys("bindings"):
		var action := StringName(entry)
		var code := int(cfg.get_value("bindings", entry, 0))
		if action in REBINDABLE_ACTIONS and is_bindable_code(code):
			key_bindings[action] = code
	for action: StringName in key_bindings.keys():
		for other in REBINDABLE_ACTIONS:
			if other != action and not key_bindings.has(other) and default_key(other) == key_bindings[action] \
					and _contexts_overlap(action, other) and not _shared(action, other, key_bindings[action]):
				key_bindings.erase(action)
				break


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
	if not fullscreen:
		_fit_window.call_deferred()


## Fenetre plus grande que l'ecran (1920x1080 sur un portable 1366x768, Steam Deck) : on la
## reduit, en gardant ses proportions, et on la centre. Sinon le bas de l'interface sort de
## l'ecran et ses boutons ne se cliquent plus (playtest 2026-12).
func _fit_window() -> void:
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var current := DisplayServer.window_get_size()
	var frame := (DisplayServer.window_get_size_with_decorations() - current).max(Vector2i.ZERO)
	var room := usable.size - frame
	if usable.size == Vector2i.ZERO or (current.x <= room.x and current.y <= room.y):
		return
	var factor := minf(float(room.x) / current.x, float(room.y) / current.y)
	var fitted := Vector2i((Vector2(current) * factor).floor())
	DisplayServer.window_set_size(fitted)
	DisplayServer.window_set_position(usable.position + (usable.size - fitted - frame) / 2 + Vector2i(frame.x >> 1, frame.y - (frame.x >> 1)))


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
	cfg.set_value("player", "color", color)
	cfg.set_value("player", "hat", hat)
	cfg.set_value("player", "emoji", emoji)
	cfg.set_value("player", "xp", xp)
	cfg.set_value("player", "language", language)
	cfg.set_value("player", "host_lang", host_lang)
	cfg.set_value("player", "lobby_filter", lobby_filter)
	cfg.set_value("settings", "master_volume", master_volume)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("settings", "fullscreen", fullscreen)
	cfg.set_value("settings", "vsync", vsync)
	cfg.set_value("settings", "max_fps", max_fps)
	cfg.set_value("settings", "graphics", graphics)
	cfg.set_value("settings", "auto_graphics", auto_graphics)
	cfg.set_value("settings", "field_of_view", field_of_view)
	cfg.set_value("settings", "show_fps", show_fps)
	cfg.set_value("settings", "system_cursor", system_cursor)
	cfg.set_value("settings", "dark_mode", dark_mode)
	cfg.set_value("settings", "voice_enabled", voice_enabled)
	cfg.set_value("settings", "mic_device", mic_device)
	cfg.set_value("settings", "mic_gain", mic_gain)
	cfg.set_value("settings", "voice_volume", voice_volume)
	cfg.set_value("settings", "push_to_talk", push_to_talk)
	cfg.set_value("settings", "player_volumes", player_volumes)
	cfg.set_value("settings", "text_size", text_size)
	cfg.set_value("settings", "twitch_channel", twitch_channel)
	cfg.set_value("settings", "twitch_mode", twitch_mode)
	cfg.set_value("settings", "show_chat", show_chat)
	cfg.set_value("settings", "crowd_shouts", crowd_shouts)
	write_bindings(cfg)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("player", "name", ""))
	var saved_color: Variant = cfg.get_value("player", "color", false)
	if saved_color is Color and (saved_color as Color).a > 0.0:
		# Couleur libre de l'ancien color picker (ou palette changee) : la pastille la plus proche.
		color = Net.PLAYER_COLORS[Net.nearest_color_index(Color(saved_color, 1.0))]
	elif saved_color is Color:
		color = Color.TRANSPARENT
	else:
		# Profil d'avant le color picker : un numero dans la palette de 8 couleurs d'alors.
		var old_index := int(cfg.get_value("player", "color_index", -1))
		color = Net.PLAYER_COLORS[Net.nearest_color_index(_OLD_PALETTE[old_index])] \
				if old_index >= 0 and old_index < _OLD_PALETTE.size() else Color.TRANSPARENT
	hat = str(cfg.get_value("player", "hat", ""))
	emoji = Emojis.valid(str(cfg.get_value("player", "emoji", Emojis.DEFAULT)))
	var saved_language := str(cfg.get_value("player", "language", "en"))
	language = saved_language if saved_language in LANGUAGES else "en"
	var saved_host_lang := str(cfg.get_value("player", "host_lang", ""))
	host_lang = saved_host_lang if saved_host_lang in LANGUAGES else ""
	var saved_filter: Variant = cfg.get_value("player", "lobby_filter", PackedStringArray())
	lobby_filter = []
	if saved_filter is PackedStringArray:
		for code: String in saved_filter:
			if code in LANGUAGES and code not in lobby_filter:
				lobby_filter.append(code)
	master_volume = clampf(float(cfg.get_value("settings", "master_volume", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("settings", "music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", sfx_volume)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(cfg.get_value("settings", "mouse_sensitivity", mouse_sensitivity)), 0.2, 3.0)
	fullscreen = bool(cfg.get_value("settings", "fullscreen", fullscreen))
	vsync = bool(cfg.get_value("settings", "vsync", vsync))
	max_fps = maxi(int(cfg.get_value("settings", "max_fps", max_fps)), 0)
	graphics = clampi(int(cfg.get_value("settings", "graphics", graphics)), GRAPHICS_AUTO, 2)
	auto_graphics = clampi(int(cfg.get_value("settings", "auto_graphics", auto_graphics)), 0, 2)
	field_of_view = clampf(float(cfg.get_value("settings", "field_of_view", field_of_view)), 50.0, 110.0)
	show_fps = bool(cfg.get_value("settings", "show_fps", show_fps))
	system_cursor = bool(cfg.get_value("settings", "system_cursor", system_cursor))
	dark_mode = bool(cfg.get_value("settings", "dark_mode", dark_mode))
	voice_enabled = bool(cfg.get_value("settings", "voice_enabled", voice_enabled))
	mic_device = str(cfg.get_value("settings", "mic_device", mic_device))
	var saved_gain := float(cfg.get_value("settings", "mic_gain", mic_gain))
	# Sous le minimum : gain mis a 0 par la molette en faisant defiler les Parametres (playtest
	# 2026-12). Ces micros etaient muets : ils reprennent le gain normal.
	mic_gain = minf(saved_gain, MAX_MIC_GAIN) if saved_gain >= MIN_MIC_GAIN else 1.0
	voice_volume = clampf(float(cfg.get_value("settings", "voice_volume", voice_volume)), 0.0, MAX_VOICE_VOLUME)
	push_to_talk = bool(cfg.get_value("settings", "push_to_talk", push_to_talk))
	var saved_volumes: Variant = cfg.get_value("settings", "player_volumes", {})
	player_volumes = {}
	if saved_volumes is Dictionary:
		for key: Variant in saved_volumes:
			player_volumes[str(key)] = clampf(float(saved_volumes[key]), 0.0, MAX_VOICE_VOLUME)
	text_size = clampf(float(cfg.get_value("settings", "text_size", text_size)), TEXT_SIZES[0], TEXT_SIZES[-1])
	twitch_channel = str(cfg.get_value("settings", "twitch_channel", ""))
	# Ancien profil sans ce reglage : mode actif s'il avait deja une chaine.
	twitch_mode = bool(cfg.get_value("settings", "twitch_mode", not twitch_channel.is_empty()))
	show_chat = bool(cfg.get_value("settings", "show_chat", show_chat))
	crowd_shouts = bool(cfg.get_value("settings", "crowd_shouts", crowd_shouts))
	read_bindings(cfg)
	xp = maxi(int(cfg.get_value("player", "xp", 0)), 0)
	# Ancien profil (chapeaux gagnes au hasard) : un chapeau pas encore debloque est retire.
	if not owns_hat(hat):
		hat = ""
