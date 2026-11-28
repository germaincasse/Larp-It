extends Node
## Profil local du joueur : pseudo, couleur preferee, chapeau equipe, emoji (tete de
## l'avatar), cosmetiques debloques.
## Sauvegarde dans user://profile.cfg. Les bots et les instances lancees avec --name
## ne sauvegardent rien (plusieurs instances partagent le meme dossier user://).

signal changed

const SAVE_PATH := "user://profile.cfg"

## Chapeaux possedes des la premiere partie.
const STARTER_HATS: PackedStringArray = ["cap"]
## Langues proposees. La premiere est la langue par defaut.
const LANGUAGES: PackedStringArray = ["en", "fr", "zh_CN", "ru", "es", "pt_BR", "de", "ja", "pl", "ko"]

var player_name: String = ""
var color_index: int = -1  ## -1 = laisse l'hote choisir une couleur libre
var hat: String = ""
var emoji: String = Emojis.DEFAULT
var unlocked_hats: PackedStringArray = []
## Langue du jeu (une de LANGUAGES, "en" par defaut). Regle les textes, et pour l'hote la
## langue des sujets et de la recherche (anglais s'il n'y a pas de sujets dans sa langue).
var language: String = "en"

var _read_only := false


func _ready() -> void:
	_load()
	if Args.has("lang"):
		language = Args.get_str("lang")
	TranslationServer.set_locale(language)
	if Args.has("name"):
		player_name = Args.get_str("name")
		_read_only = true
	if Args.has("bot"):
		_read_only = true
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


func set_language(code: String) -> void:
	language = code if code in LANGUAGES else "en"
	TranslationServer.set_locale(language)
	save()


func owns_hat(hat_id: String) -> bool:
	return hat_id.is_empty() or hat_id in unlocked_hats


## Debloque un chapeau. Renvoie false s'il etait deja possede.
func unlock_hat(hat_id: String) -> bool:
	if hat_id in unlocked_hats:
		return false
	unlocked_hats.append(hat_id)
	save()
	return true


func save() -> void:
	changed.emit()
	if _read_only:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "color_index", color_index)
	cfg.set_value("player", "hat", hat)
	cfg.set_value("player", "emoji", emoji)
	cfg.set_value("player", "unlocked_hats", unlocked_hats)
	cfg.set_value("player", "language", language)
	cfg.save(SAVE_PATH)


func _load() -> void:
	unlocked_hats = STARTER_HATS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("player", "name", ""))
	color_index = int(cfg.get_value("player", "color_index", -1))
	hat = str(cfg.get_value("player", "hat", ""))
	emoji = Emojis.valid(str(cfg.get_value("player", "emoji", Emojis.DEFAULT)))
	var saved_language := str(cfg.get_value("player", "language", "en"))
	language = saved_language if saved_language in LANGUAGES else "en"
	var saved: Variant = cfg.get_value("player", "unlocked_hats", STARTER_HATS)
	if saved is PackedStringArray or saved is Array:
		for hat_id: String in saved:
			if hat_id not in unlocked_hats:
				unlocked_hats.append(hat_id)
