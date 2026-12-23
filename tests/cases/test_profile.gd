extends "res://tests/test_case.gd"
## autoloads/profile.gd : valeurs par defaut, codes de touches, reglages bornes. On travaille sur
## une instance neuve (jamais ajoutee a l'arbre, _read_only) : rien n'est ecrit dans user://.

const ProfileScript := preload("res://autoloads/profile.gd")


func _fresh() -> Node:
	var profile: Node = ProfileScript.new()
	profile._read_only = true
	return profile


func _key(code: Key, physical: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	if physical:
		event.physical_keycode = code
	else:
		event.keycode = code
	return event


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event


func test_defaults() -> void:
	var p := _fresh()
	eq(p.language, "en", "langue par defaut")
	eq(p.LANGUAGES[0], "en", "la premiere langue est la langue par defaut")
	eq(p.emoji, Emojis.DEFAULT, "emoji par defaut")
	eq(p.hat, "", "pas de chapeau")
	eq(p.xp, 0, "xp")
	eq(p.level(), 1, "niveau d'un profil neuf")
	eq(p.color.a, 0.0, "couleur : laisse l'hote choisir")
	eq(p.color_index(), -1, "pas de couleur preferee")
	for volume in ["master_volume", "music_volume", "sfx_volume", "voice_volume"]:
		ok(p.get(volume) >= 0.0 and p.get(volume) <= 1.0, "%s dans 0..1" % volume)
	ok(p.mic_gain >= p.MIN_MIC_GAIN and p.mic_gain <= p.MAX_MIC_GAIN, "mic_gain borne, jamais 0")
	ok(p.field_of_view >= 50.0 and p.field_of_view <= 110.0, "champ de vision dans les bornes de son reglage")
	ok(p.mouse_sensitivity >= 0.2 and p.mouse_sensitivity <= 3.0, "sensibilite dans les bornes de son reglage")
	eq(p.active_twitch_channel(), "", "pas de chaine Twitch sans mode Twitch")
	p.free()


func test_languages_have_game_content() -> void:
	var p := _fresh()
	var seen := {}
	for lang in p.LANGUAGES:
		ok(not seen.has(lang), "langue %s en double" % lang)
		seen[lang] = true
		ok(FileAccess.file_exists("res://data/topics_%s.json" % lang), "data/topics_%s.json manquant" % lang)
	p.free()


func test_host_language_and_twitch_channel() -> void:
	var p := _fresh()
	p.language = "fr"
	eq(p.host_language(), "fr", "sans choix, la langue du jeu")
	p.host_lang = "de"
	eq(p.host_language(), "de", "langue choisie par l'hote")
	p.host_lang = "klingon"
	eq(p.host_language(), "fr", "langue inconnue ignoree")
	p.twitch_channel = "someone"
	eq(p.active_twitch_channel(), "", "mode Twitch coupe : chaine non partagee")
	p.twitch_mode = true
	eq(p.active_twitch_channel(), "someone", "mode Twitch actif")
	p.free()


func test_colors() -> void:
	var p := _fresh()
	var palette: Array[Color] = autoload("Net").PLAYER_COLORS
	p.color = palette[2]
	eq(p.color_index(), 2, "index de la couleur")
	eq(p.look_color(), palette[2], "apercu : la couleur choisie")
	p.color = Color.TRANSPARENT
	eq(p.look_color(), palette[0], "apercu sans couleur : la premiere de la palette")
	p.free()


func test_xp_and_levels() -> void:
	var p := _fresh()
	var unlocked: Array[String] = p.add_xp(-500)
	eq(p.xp, 0, "un gain negatif n'enleve rien")
	eq(unlocked.size(), 0, "aucun chapeau")
	unlocked = p.add_xp(Cosmetics.LEVEL_XP[1])
	eq(p.level(), 2, "niveau 2 au seuil exact")
	eq(unlocked, Cosmetics.hats_between(1, 2), "chapeaux debloques au niveau 2")
	ok(p.owns_hat(""), "sans chapeau : toujours permis")
	ok(p.owns_hat("party") == (Cosmetics.hat_level("party") <= 2), "owns_hat suit le niveau")
	ok(not p.owns_hat("inconnu"), "chapeau inconnu : jamais")
	p.free()


func test_event_code() -> void:
	eq(Profile.event_code(_key(KEY_W)), KEY_W, "touche physique")
	eq(Profile.event_code(_key(KEY_A, false)), KEY_A, "sans physical_keycode : keycode")
	eq(Profile.event_code(_mouse(MOUSE_BUTTON_LEFT)), -1, "clic gauche")
	eq(Profile.event_code(_mouse(MOUSE_BUTTON_RIGHT)), -2, "clic droit")
	eq(Profile.event_code(_mouse(MOUSE_BUTTON_MIDDLE)), -3, "clic milieu")
	eq(Profile.event_code(_mouse(MOUSE_BUTTON_WHEEL_UP)), 0, "la molette ne se lie pas")
	eq(Profile.event_code(InputEventMouseMotion.new()), 0, "autre evenement")
	eq(Profile.event_code(InputEventKey.new()), 0, "touche vide")


func test_bindable_codes_and_round_trip() -> void:
	ok(Profile.is_bindable_code(KEY_W), "touche")
	ok(Profile.is_bindable_code(-1) and Profile.is_bindable_code(-2), "boutons de souris")
	ok(not Profile.is_bindable_code(0), "0 : rien")
	ok(not Profile.is_bindable_code(-int(MOUSE_BUTTON_WHEEL_UP)), "molette")
	for code in [KEY_W, KEY_SPACE, KEY_TAB, -1, -2, -3]:
		var event: InputEvent = Profile.event_for_code(code)
		eq(Profile.event_code(event), code, "aller-retour du code %d" % code)
		eq(event.device, -1, "evenement pour tous les peripheriques (Godot 4.7)")


func test_default_bindings_are_valid_and_conflict_free() -> void:
	var p := _fresh()
	for action in p.REBINDABLE_ACTIONS:
		if not ok(InputMap.has_action(action), "action %s absente de project.godot" % action):
			continue
		var code: int = p.default_key(action)
		ok(p.is_bindable_code(code), "action %s sans touche par defaut utilisable" % action)
		var other: StringName = p.key_conflict(action, code)
		ok(other == &"", "la touche par defaut de %s est aussi utilisee par %s" % [action, other])
	p.free()


func test_key_conflicts_are_refused_without_saving() -> void:
	var p := _fresh()
	var taken: int = p.default_key(&"move_forward")
	var other: StringName = p.key_conflict(&"move_back", taken)
	eq(other, &"move_forward", "une touche prise par une action du meme contexte est refusee")
	ok(p.key_conflict(&"move_back", KEY_F24) == &"", "touche libre")
	p.free()


## Fenetre des Parametres liberee (changement de scene) : Profile ne garde aucune connexion vers elle.
func test_settings_window_leaves_no_listener() -> void:
	var profile := autoload("Profile")
	var before: int = profile.changed.get_connections().size()
	var window: Node = load("res://scenes/menu/settings_window.tscn").instantiate()
	profile.get_tree().root.add_child(window)
	ok(profile.changed.get_connections().size() > before, "la fenetre ecoute le profil")
	window.free()
	eq(profile.changed.get_connections().size(), before, "plus rien apres sa liberation")


## Volume d'un joueur precis : borne, et oublie quand il revient a 100 %.
func test_player_volume() -> void:
	var p := _fresh()
	near(p.player_volume("steam:1"), 1.0, 0.001, "sans reglage : 100 %")
	p.set_player_volume("steam:1", 0.0)
	near(p.player_volume("steam:1"), 0.0, 0.001, "coupe")
	p.set_player_volume("steam:1", 99.0)
	near(p.player_volume("steam:1"), p.MAX_VOICE_VOLUME, 0.001, "borne")
	p.set_player_volume("steam:1", 1.0)
	ok(p.player_volumes.is_empty(), "100 % : rien a garder")
	p.free()


## Taille des textes : appliquee une seule fois par texte, et rendue a l'identique a 100 %.
func test_text_size_scales_once_and_comes_back() -> void:
	var profile := autoload("Profile")
	var text_size := autoload("TextSize")
	var before: float = profile.text_size
	var theme_before: int = Office.theme().default_font_size
	profile.text_size = 1.0
	text_size._apply()
	var base: int = Office.theme().default_font_size
	var label := Office.label("x", 20)
	profile.get_tree().root.add_child(label)
	profile.text_size = 1.3
	text_size._apply()
	eq(label.get_theme_font_size("font_size"), 26, "texte deja la")
	label.get_parent().remove_child(label)
	profile.get_tree().root.add_child(label)
	eq(label.get_theme_font_size("font_size"), 26, "remis dans l'arbre : pas agrandi deux fois")
	label.add_theme_font_size_override("font_size", 10)
	text_size.scale_control(label)
	eq(label.get_theme_font_size("font_size"), 13, "nouvelle taille posee par le jeu")
	eq(Office.theme().default_font_size, roundi(base * 1.3), "theme")
	profile.text_size = 1.0
	text_size._apply()
	eq(label.get_theme_font_size("font_size"), 10, "retour a 100 %")
	eq(Office.theme().default_font_size, base, "theme rendu")
	label.free()
	profile.text_size = before
	text_size._apply()
	eq(Office.theme().default_font_size, theme_before, "theme comme avant le test")
