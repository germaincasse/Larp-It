extends Node
## Verifie la lecture du chat Twitch (autoload Twitch) sans reseau : nom de chaine, ligne
## IRC avec emotes, liste des chatters. Charge aussi les scripts qui l'utilisent. Lancer :
##   godot --headless --path . res://tools/check_twitch.tscn


func _ready() -> void:
	var fails := 0
	fails += _check(Twitch.clean_channel(" #MyChannel ") == "mychannel", "clean_channel #")
	fails += _check(Twitch.clean_channel("https://www.twitch.tv/Foo/") == "foo", "clean_channel url")
	var emotes: Dictionary = Twitch._native_emotes("25:0-4,12-16/1902:6-10", "Kappa Keepo Kappa")
	fails += _check(emotes.size() == 2 and str(emotes.get("Kappa", "")).contains("/v2/25/"), "emotes natives : %s" % emotes)
	fails += _check(emotes.has("Keepo"), "emote Keepo")
	# FrankerFaceZ (KEKW...) : globales filtrees par default_sets, urls "//" completees.
	var ffz := {}
	Twitch._add_ffz(ffz, {"default_sets": [3.0], "sets": {
		"3": {"emoticons": [{"name": "LilZ", "urls": {"1": "//cdn.frankerfacez.com/emote/28136/1"}}]},
		"4": {"emoticons": [{"name": "Hidden", "urls": {"1": "https://x/1"}}]}}}, [3.0])
	Twitch._add_ffz(ffz, {"sets": {"9": {"emoticons": [{"name": "KEKW", "urls": {"1": "https://cdn.frankerfacez.com/emote/381875/1"}}]}}})
	Twitch._add_ffz(ffz, {"sets": {"9": {"emoticons": [{"name": "catJAM", "urls": {"1": "https://cdn.frankerfacez.com/emote/720564/1"},
		"animated": {"1": "https://cdn.frankerfacez.com/emote/720564/animated/1"}}]}}})
	fails += _check(ffz.keys() == ["LilZ", "KEKW", "catJAM"] and str(ffz["LilZ"]).begins_with("https://"), "FFZ : %s" % str(ffz))
	fails += _check(ffz["catJAM"] == "https://cdn.frankerfacez.com/emote/720564/animated/1.gif", "FFZ anime : %s" % ffz["catJAM"])
	var seen: Array = []
	Twitch.message_received.connect(func(a: String, t: String, _c: Color, e: Dictionary, ch: String) -> void:
		seen.append([a, t, e, ch]))
	Twitch._global_emotes = {"OMEGALUL": "https://example.invalid/x.webp"}
	Twitch._rooms = {"other": {"id": "2", "emotes": {"OMEGALUL": "https://example.invalid/own.png"}, "icon": "https://example.invalid/icon.png"}}
	for url in ["https://example.invalid/x.webp", "https://example.invalid/own.png"]:
		Twitch._textures[url] = null  # deja "charge" (echec) : pas de reseau
	Twitch._on_line("@color=#FF0000;display-name=Bob;emotes= :bob!bob@bob.tmi.twitch.tv PRIVMSG #chan :hello OMEGALUL")
	Twitch._on_line("@display-name=;emotes= :alice!alice@alice.tmi.twitch.tv PRIVMSG #chan :\u0001ACTION waves\u0001")
	Twitch._on_line("@display-name=Carl;emotes=;room-id=2 :carl!carl@carl.tmi.twitch.tv PRIVMSG #other :OMEGALUL")
	Twitch._flush_queue()
	fails += _check(seen.is_empty(), "messages retenus MESSAGE_DELAY_MS avant d'etre affiches")
	for entry: Array in Twitch._queue:
		entry[7] = 0  # vieillis : le delai de moderation est passe
	Twitch._flush_queue()
	fails += _check(seen.size() == 3, "3 messages attendus, %d" % seen.size())
	if seen.size() == 3:
		fails += _check(seen[0][0] == "Bob" and seen[0][1] == "hello OMEGALUL" and seen[0][2].has("OMEGALUL"), "message Bob : " + str(seen[0]))
		fails += _check(seen[1][0] == "alice" and seen[1][1] == "waves", "/me alice : " + str(seen[1]))
		# Une emote de la chaine passe devant la globale du meme nom.
		fails += _check(seen[2][3] == "other" and seen[2][2]["OMEGALUL"] == "https://example.invalid/own.png", "Carl : " + str(seen[2]))
	fails += _check(Twitch.chatters.keys() == ["Bob", "alice", "Carl"], "chatters : " + str(Twitch.chatters.keys()))
	fails += _check(Twitch.chatters["Bob"]["color"] == Color.RED and Twitch.chatters["Carl"]["channel"] == "other", "chatters : " + str(Twitch.chatters))
	# Image de chaine : seulement avec plusieurs chaines.
	var icon := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	Twitch._textures["https://example.invalid/icon.png"] = icon
	Twitch._channels = PackedStringArray(["other"])
	fails += _check(Twitch.channel_icon("other") == null, "pas d'image avec une seule chaine")
	Twitch._channels = PackedStringArray(["chan", "other"])
	fails += _check(Twitch.channel_icon("other") == icon and Twitch.channel_icon("chan") == null, "image de chaine")
	fails += _check(Net._clean_twitch("https://twitch.tv/Some_Guy") == "some_guy" and Net._clean_twitch("a b") == "", "Net._clean_twitch")
	# Mannequins : un siege pris puis libere, nom et image.
	var crowd := ChatterCrowd.new()
	add_child(crowd)
	await crowd.setup([Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3(1, 0, 0))] as Array[Transform3D])
	# Le corps se fige seulement avec un vrai rendu (squelette du RenderingServer) : pas en --headless.
	if DisplayServer.get_name() != "headless":
		fails += _check(ChatterCrowd._body_mesh is ArrayMesh and ChatterCrowd._body_mesh.get_surface_count() > 0, "corps fige de l'Avatar")
	fails += _check(ChatterCrowd._head_top > 1.0 and ChatterCrowd._head_top < 2.0, "haut de la tete assise : %s" % ChatterCrowd._head_top)
	crowd.seat(1, "Carl", Color.BLUE, icon)
	fails += _check(crowd._labels.has(1) and (crowd._labels[1] as Label3D).get_node_or_null(^"Icon") != null, "mannequin : nom + image")
	var before := crowd.get_child_count()
	crowd.say(1, "hello OMEGALUL", {"OMEGALUL": "https://example.invalid/icon.png"})
	fails += _check(crowd._jumps.has(1) and crowd.get_child_count() == before + 1 and crowd._bubbles == 1, "message : saut + bulle")
	crowd.say(1, "chut", {}, false)
	fails += _check(crowd._bubbles == 1, "messages du public coupes : pas de bulle")
	crowd.clear_seat(1)  # (le MultiMesh ne se relit pas en --headless : le rendu est factice)
	fails += _check(not crowd._labels.has(1) and not crowd._jumps.has(1), "mannequin libere")
	for path in ["res://scenes/talk/chat_message.gd", "res://scenes/talk/stream_overlay.gd",
			"res://scenes/menu/settings_window.gd", "res://scenes/phases/stage_phase.gd"]:
		fails += _check(load(path) != null, "script %s" % path)
	var line := (load("res://scenes/talk/chat_message.tscn") as PackedScene).instantiate() as ChatMessage
	add_child(line)
	line.setup("Bob", "hi [b]x[/b] OMEGALUL", Color.RED, {"OMEGALUL": "https://example.invalid/x.webp"}, icon)
	fails += _check(line.get_parsed_text().contains("[b]x[/b]") and line.get_parsed_text().contains("OMEGALUL"), "ligne : %s" % line.get_parsed_text())
	# GIF anime : 2 images, la 2e garde le rouge de la 1re sous son pixel transparent.
	var frames := GifDecoder.decode(_tiny_gif())
	fails += _check(frames.size() == 2, "GIF : 2 images attendues, %d" % frames.size())
	if frames.size() == 2:
		var a: Image = frames[0][0]
		var b: Image = frames[1][0]
		fails += _check(a.get_pixel(0, 0) == Color.RED and a.get_pixel(1, 0) == Color(0, 1, 0), "GIF image 1")
		fails += _check(b.get_pixel(0, 0) == Color.RED and b.get_pixel(1, 0) == Color.BLUE, "GIF image 2")
		fails += _check(is_equal_approx(frames[1][1], 0.2), "GIF delai %s" % frames[1][1])
		fails += _check(GifDecoder.to_texture(frames) is AnimatedTexture, "GIF -> AnimatedTexture")
	fails += _check(GifDecoder.decode(PackedByteArray([71, 73, 70, 56, 57, 97, 9])).is_empty(), "GIF tronque")
	# Mots du chat qui font lancer un objet aux spectateurs (stage_phase.gd).
	var stage: GDScript = load("res://scenes/phases/stage_phase.gd")
	for case: Array in [["TOMATO!!", &"tomato"], ["throw some flowers", &"rose"], ["paper, banana", &"paper_ball"],
			["bananas?", &"banana"], ["tomatoland", &""], ["", &""]]:
		fails += _check(stage.chat_throw_item(case[0]) == case[1], "lancer du chat : %s" % case[0])
	print("check_twitch: %s" % ("OK" if fails == 0 else "%d echec(s)" % fails))
	get_tree().quit(1 if fails > 0 else 0)


## GIF 2x1, 4 couleurs (rouge, vert, bleu, noir), 2 images a 20 cs : rouge|vert, puis
## transparent|bleu en gardant l'image d'avant. LZW sans dictionnaire : un "clear" avant chaque pixel.
func _tiny_gif() -> PackedByteArray:
	var gif := "GIF89a".to_ascii_buffer()
	gif.append_array([2, 0, 1, 0, 0x81, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0])
	for pixels: Array in [[0, 1], [3, 2]]:
		gif.append_array([0x21, 0xF9, 4, 0x05, 20, 0, 3, 0])  # garder, transparent = 3
		gif.append_array([0x2C, 0, 0, 0, 0, 2, 0, 1, 0, 0, 2])
		var bytes := PackedByteArray()
		var acc := 0
		var n := 0
		for code: int in [4, pixels[0], 4, pixels[1], 5]:
			acc |= code << n
			n += 3
			while n >= 8:
				bytes.append(acc & 255)
				acc >>= 8
				n -= 8
		if n > 0:
			bytes.append(acc & 255)
		gif.append(bytes.size())
		gif.append_array(bytes)
		gif.append(0)
	gif.append(0x3B)
	return gif


func _check(ok: bool, what: String) -> int:
	if not ok:
		push_error("check_twitch: " + what)
	return 0 if ok else 1
