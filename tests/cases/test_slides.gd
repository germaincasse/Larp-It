extends "res://tests/test_case.gd"
## Application Pointless : diaporama relu a l'arrivee (expose et coequipiers), zones placees dans la diapositive, texte des joueurs
## jamais lu comme du BBCode, resultats de la recherche d'images, disposition a quatre fenetres.

const SlideDeckScript := preload("res://scripts/desktop/slide_deck.gd")
const FetcherScript := preload("res://scripts/web/subject_image_fetcher.gd")
const ScreenStateScript := preload("res://scripts/desktop/screen_state.gd")


func test_talk_deck_is_cleaned_and_capped() -> void:
	var text := {"kind": "text", "rect": Rect2(0.9, -0.5, 3.0, 0.01), "text": "T".repeat(900), "size": 99, "effect": -4}
	var image := {"kind": "image", "rect": Rect2(0.1, 0.1, 0.5, 0.5), "jpg": PackedByteArray([1, 2])}
	var clean: Variant = SlideDeckScript.clean([{"bg": 42, "transition": 2, "zones": [text, image]}], true)
	ok(clean is Array and (clean as Array).size() == 1, "une diapositive valide passe")
	var slide: Dictionary = clean[0]
	eq(slide["bg"], SlideDeckScript.BACKGROUNDS.size() - 1, "fond ramene dans la liste")
	var zone: Dictionary = slide["zones"][0]
	eq(str(zone["text"]).length(), SlideDeckScript.MAX_TEXT, "texte coupe")
	eq(zone["rect"], Rect2(0.0, 0.0, 1.0, SlideDeckScript.MIN_ZONE), "zone ramenee dans la diapositive")
	eq(zone["size"], SlideDeckScript.SIZES.size() - 1, "taille ramenee dans la liste")
	eq(zone["effect"], 0, "effet ramene dans la liste")
	ok(not (slide["zones"][1] as Dictionary).has("image"), "pas d'adresse dans un diaporama d'expose")
	var too_many: Array = []
	for i in SlideDeckScript.MAX_SLIDES + 1:
		too_many.append({"zones": []})
	eq(SlideDeckScript.clean(too_many, true), null, "trop de diapositives : refuse")
	var crowded: Array = []
	for i in SlideDeckScript.MAX_ZONES + 1:
		crowded.append(text)
	eq(SlideDeckScript.clean([{"zones": crowded}], true), null, "trop de zones : refuse")
	# Plafond d'images : seulement s'il est plus bas que le nombre de zones possibles (une seule
	# diapositive de 5 zones depuis le playtest du 2026-12 : les zones plafonnent deja les images).
	if SlideDeckScript.MAX_IMAGES < SlideDeckScript.MAX_SLIDES * SlideDeckScript.MAX_ZONES:
		var pictures: Array = []
		for i in SlideDeckScript.MAX_IMAGES + 1:
			pictures.append({"zones": [image]})
		pictures.resize(mini(pictures.size(), SlideDeckScript.MAX_SLIDES))
		pictures[0] = {"zones": [image, image]}
		eq(SlideDeckScript.clean(pictures, true), null, "trop d'images dans le diaporama : refuse")
	var huge := PackedByteArray()
	huge.resize(SlideDeckScript.MAX_IMAGE_BYTES + 1)
	eq(SlideDeckScript.clean([{"zones": [{"kind": "image", "rect": Rect2(), "jpg": huge}]}], true), null, "image trop lourde : refuse")
	eq(SlideDeckScript.clean([{"zones": [{"kind": "video", "rect": Rect2()}]}], true), null, "zone inconnue : refuse")
	eq(SlideDeckScript.clean([{"zones": [{"kind": "text", "rect": "pas un rectangle"}]}], true), null, "zone sans rectangle : refuse")
	eq(SlideDeckScript.clean([{"zones": [{"kind": "text", "rect": Rect2(NAN, 0, 1, 1)}]}], true), null, "rectangle NaN : refuse")
	eq(SlideDeckScript.clean("pas un tableau", true), null, "pas un tableau : refuse")


func test_team_deck_keeps_only_web_image_addresses() -> void:
	var game := autoload("Game")
	var zone := func(url: String) -> Dictionary: return {"kind": "image", "rect": Rect2(0, 0, 0.5, 0.5), "image": url}
	var deck: Variant = game.team_value("deck", [{"zones": [zone.call("https://example.org/cat.jpg")]}])
	ok(deck is Array, "diaporama de coequipier valide")
	eq(deck[0]["zones"][0]["image"], "https://example.org/cat.jpg", "image du web gardee")
	ok(not (deck[0]["zones"][0] as Dictionary).has("jpg"), "pas d'octets entre coequipiers")
	eq(game.team_value("deck", [{"zones": [zone.call("file:///C:/secret.png")]}]), null, "fichier local : refuse")
	eq(game.team_value("deck", [{"zones": [zone.call("res://icon.svg")]}]), null, "ressource du jeu : refuse")


func test_new_zones_fit_the_slide() -> void:
	var slide: Dictionary = SlideDeckScript.new_slide()
	eq(SlideDeckScript.clean([slide], false)[0], slide, "une diapositive neuve passe telle quelle")
	var wide: Dictionary = SlideDeckScript.image_zone("https://a.org/x.jpg", 4.0)
	var rect: Rect2 = wide["rect"]
	ok(rect.end.x <= 1.0 and rect.end.y <= 1.0 and rect.size.x <= 0.8 + 0.001, "image tres large : dans la diapositive")
	ok(is_equal_approx(rect.size.x / rect.size.y * SlideDeckScript.ASPECT, 4.0), "image a sa forme")
	eq(SlideDeckScript.text_color(0), Color("1B1E24"), "texte sombre sur fond clair")
	eq(SlideDeckScript.text_color(5), Color.WHITE, "texte blanc sur fond sombre")


func test_reveal_steps_are_compacted_and_clamped() -> void:
	var zone := func(step: Variant, enter: Variant) -> Dictionary:
		return {"kind": "text", "rect": Rect2(0, 0, 0.5, 0.5), "text": "x", "step": step, "enter": enter}
	var slide: Dictionary = SlideDeckScript.clean([{"zones": [zone.call(0, 1), zone.call(5, 99), zone.call(5, -1), zone.call(2, "x")]}], true)[0]
	var steps: Array = slide["zones"].map(func(z: Dictionary) -> int: return z["step"])
	eq(steps, [0, 2, 2, 1], "clics renumerotes sans trou, dans le meme ordre")
	eq(slide["zones"][1]["enter"], SlideDeckScript.ENTRANCES.size() - 1, "entree ramenee dans la liste")
	eq(slide["zones"][2]["enter"], 0, "entree negative : la premiere")
	eq(slide["zones"][3]["enter"], 0, "entree pas un nombre : la premiere")
	eq(SlideDeckScript.builds(slide), 2, "deux clics pour tout montrer")
	var far: Dictionary = SlideDeckScript.clean([{"zones": [zone.call(9999, 0)]}], true)[0]
	eq(far["zones"][0]["step"], 1, "clic enorme : le premier")


func test_speaker_clicks_reveal_zones_then_turn_slides() -> void:
	var zone := func(step: int) -> Dictionary: return {"kind": "text", "rect": Rect2(), "text": "", "step": step, "enter": 0}
	var deck := [{"zones": [zone.call(0), zone.call(1), zone.call(2)]}, {"zones": [zone.call(0)]}, {"zones": [zone.call(1)]}]
	var next := func(slide: int, build: int, direction: int) -> Vector2i:
		return SlideDeckScript.next_position(deck, slide, build, direction)
	eq(next.call(0, 0, 1), Vector2i(0, 1), "premier clic : la zone suivante")
	eq(next.call(0, 2, 1), Vector2i(1, 0), "tout est montre : diapositive suivante")
	eq(next.call(1, 0, 1), Vector2i(2, 0), "diapositive sans clic : on passe")
	eq(next.call(2, 1, 1), Vector2i(2, 1), "fin du diaporama : on reste")
	eq(next.call(0, 2, -1), Vector2i(0, 1), "retour : cache le dernier clic")
	eq(next.call(2, 0, -1), Vector2i(1, 0), "retour au debut d'une diapositive : la precedente")
	eq(next.call(1, 0, -1), Vector2i(0, 2), "la precedente revient toute montree")
	eq(next.call(0, 0, -1), Vector2i(0, 0), "debut du diaporama : on reste")


func test_player_text_never_opens_a_bbcode_tag() -> void:
	var code: String = SlideDeckScript.bbcode("[img]res://icon.svg[/img] [url=x]y[/url]", 0)
	ok(not code.contains("[img]") and not code.contains("[url"), "crochets du joueur echappes : %s" % code)
	var waved: String = SlideDeckScript.bbcode("hi", 1)
	ok(waved.begins_with("[wave") and waved.contains("hi"), "effet Wave autour du texte")
	eq(SlideDeckScript.bbcode("hi", 999), SlideDeckScript.bbcode("hi", SlideDeckScript.EFFECTS.size() - 1), "effet inconnu ramene dans la liste")


func test_bing_image_results_are_parsed() -> void:
	var html := "<a class=\"iusc\" style=\"h\" m=\"{&quot;murl&quot;:&quot;https://a.org/cat.jpg?x=1&amp;y=2&quot;,&quot;turl&quot;:&quot;https://ts1.mm.bing.net/th?id=1&quot;,&quot;t&quot;:&quot;Cat&quot;}\" href=\"#\">" \
		+ "<a class=\"iusc\" m=\"{&quot;murl&quot;:&quot;https://a.org/anim.gif&quot;}\">" \
		+ "<a class=\"iusc\" m=\"{&quot;murl&quot;:&quot;http://b.org/dog.png&quot;,&quot;turl&quot;:&quot;javascript:alert(1)&quot;}\">" \
		+ "<a class=\"iusc\" m=\"pas du json\">"
	var found: Array[Dictionary] = FetcherScript.parse_bing_images(html)
	eq(found.size(), 2, "le GIF et le JSON casse sont ignores")
	eq(found[0]["url"], "https://a.org/cat.jpg?x=1&y=2", "adresse decodee")
	eq(found[0]["thumb"], "https://ts1.mm.bing.net/th?id=1", "vignette")
	eq(found[0]["title"], "Cat", "titre")
	eq(found[1]["thumb"], "", "vignette bizarre ignoree")


func test_talk_slides_only_when_the_host_turned_them_on() -> void:
	var game := autoload("Game")
	var saved := [game.rules.slides, game.phase, game.speaker_id, game.talk_slides]
	game.rules.slides = false
	game.phase = game.Phase.TALK
	game.speaker_id = game.multiplayer.get_unique_id()
	game.talk_slides = []
	ok(not game.slides_on(), "case Slides decochee : pas de Pointless")
	game._req_talk_slides([{"zones": [{"kind": "text", "rect": Rect2(0, 0, 0.5, 0.5), "text": "x"}]}])
	ok(game.talk_slides.is_empty(), "case Slides decochee : diaporama refuse par l'hote")
	game.rules.slides = true
	ok(game.slides_on(), "case Slides cochee : Pointless disponible")
	game.rules.slides = saved[0]
	game.phase = saved[1]
	game.speaker_id = saved[2]
	game.talk_slides = saved[3]


func test_layout_carries_the_slides_window() -> void:
	var windows: Array[Dictionary] = []
	for i in ScreenStateScript.WINDOW_COUNT:
		windows.append({"visible": i == 3, "rank": i, "rect": Rect2(10 * i, 20, 300, 200)})
	var layout: Dictionary = ScreenStateScript.read_layout(ScreenStateScript.pack_layout(Vector2i(1280, 720), windows, 0.5, 7))
	eq((layout["windows"] as Array).size(), 4, "quatre fenetres")
	ok(bool(layout["windows"][3]["visible"]) and not bool(layout["windows"][0]["visible"]), "la fenetre Slides voyage")
	eq(ScreenStateScript.read_layout(PackedInt32Array([1, 1280, 720, 0, 0])), {}, "ancienne version refusee")
