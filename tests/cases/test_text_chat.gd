extends "res://tests/test_case.gd"
## Chat textuel (autoloads/text_chat.gd) et micro coupe (autoloads/voice.gd) : nettoyage du
## texte, debit autorise, actions d'entree.


func test_clean_removes_junk_and_limits_length() -> void:
	var chat := autoload("TextChat")
	eq(chat.clean("  hello   world  "), "hello world", "espaces en trop")
	eq(chat.clean("a" + String.chr(10) + "b" + String.chr(9) + "c"), "a b c", "retours a la ligne et tabulations")
	eq(chat.clean("Bob" + String.chr(0x202E) + "olleh"), "Bob olleh", "texte retourne (U+202E)")
	eq(chat.clean("x" + String.chr(0x200B) + "y"), "x y", "caractere invisible")
	eq(chat.clean(String.chr(0x202E) + "   "), "", "rien que des caracteres invisibles")
	eq(chat.clean("z".repeat(500)).length(), chat.MAX_LENGTH, "coupe a MAX_LENGTH")
	eq(chat.clean("Zoë 李 ok"), "Zoë 李 ok", "accents et CJK gardes")


func test_burst_limit() -> void:
	var chat := autoload("TextChat")
	var id := 987654
	var allowed := 0
	for i in chat.BURST + 3:
		if not chat._over_burst(id, true):
			allowed += 1
	eq(allowed, chat.BURST, "BURST messages passent, les suivants sont refuses")
	ok(not chat._over_burst(id + 1, false), "chaque joueur a son compteur")
	chat._sent_at.erase(id)


func test_input_actions_exist() -> void:
	for action in [&"toggle_mute", &"chat_open"]:
		ok(InputMap.has_action(action), "action %s absente de project.godot" % action)
	eq(autoload("TextChat").key_label(&"toggle_mute"), "M", "M comme Mute, quelle que soit la disposition")
	eq(autoload("TextChat").key_label(&"chat_open"), "T", "T pour ecrire")


func test_mute_flag_is_local_and_reversible() -> void:
	var voice := autoload("Voice")
	var before: bool = voice.muted
	voice.set_muted(true)
	ok(voice.is_mic_off(), "micro coupe")
	voice.set_muted(false)
	eq(voice.muted, false, "micro rallume")
	voice.set_muted(before)
	ok(not voice.is_muted(424242), "un joueur inconnu n'est pas muet")
