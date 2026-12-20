extends "res://tools/trailer/director.gd"
## Plans du supercut "on fait ses diapositives" (application Pointless) : SCENE=slides film.sh SORTIE plan...
## De vrais clics et de vraies touches envoyes au jeu, avec une fleche dessinee (le curseur du systeme
## n'apparait pas dans --write-movie). Les images viennent de pics/ : rien n'est pris sur internet.
## "MARK nom n" : image n, reprise par supercut.sh pour couper pile sur le geste.

const ARROW := preload("res://assets/ui/cursors/arrow.svg")
const TIP := Vector2(6, 3)  ## pointe de la fleche, dans son image
const PICS := "res://tools/trailer/pics/%s.svg"
## Fonds des vignettes : la meme image, repeinte, fait une page de resultats entiere.
const TINTS := ["", "#d9481c", "#0e7a36", "#6d28d9", "#f2c063", "#c21f2c", "#1b1e24", "#48bfe3"]

var desk: Desktop
var app: SlidesApp
var layer: CanvasLayer
var _arrow := TextureRect.new()
var _at := Vector2(1500, 900)
var _down := false


func _ready() -> void:
	# La vraie souris de la personne au clavier ne doit pas bouger dans le plan.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	var top := CanvasLayer.new()
	top.layer = 120
	add_child(top)
	_arrow.texture = CursorTheme.tinted(ARROW, Net.PLAYER_COLORS[CAST[0].color])
	_arrow.scale = Vector2.ONE * 1.25
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.hide()
	top.add_child(_arrow)
	await super()


# --- Outils ---------------------------------------------------------------------

func mark(title: String) -> void:
	print("MARK %s %d" % [title, Engine.get_process_frames()])


## Le bureau en recherche, Pointless ouvert sur `slide` ({} : neuve).
func at_slides(subject: String, slide := {}) -> void:
	Game.rules.slides = true
	if desk == null:
		desk = await at_desk()
		app = desk.slides
		layer = desk.get_parent()
		desk.browser._page_results.web = null  # vignettes posees ici, rien ne part sur le reseau
		desk.browser.page_changed.connect(_fill_thumbs)
		for id in ids():
			Net.players[id]["bot"] = false
		_arrow.show()
	brief(false, "Creatures of the deep", subject)
	desk._notepad_window.close()
	if slide.is_empty():
		desk._slides_window.hide()
	else:
		desk._slides_window.open()
		put(slide)
	await wait(0.4)


## Remplace la diapositive a l'ecran.
func put(slide: Dictionary) -> void:
	app._view.stop_editing()
	app._view.selected = -1
	Game.slides = [slide]
	for zone: Dictionary in slide["zones"]:
		if zone["kind"] == "image":
			Game.slide_images[zone["image"]] = pic(str(zone["image"]).get_file())
	app._refresh(false)


func text(rect: Rect2, value: String, size := 2, effect := 0, step := 0, enter := 0) -> Dictionary:
	var zone := SlideDeck.text_zone(rect, size)
	zone.merge({"text": value, "effect": effect, "step": step, "enter": enter}, true)
	return zone


func image(file: String, rect: Rect2, step := 0, enter := 0) -> Dictionary:
	return {"kind": "image", "rect": rect, "image": "https://pics.example/" + file, "step": step, "enter": enter}


func page(bg: int, transition: int, zones: Array) -> Dictionary:
	return {"bg": bg, "transition": transition, "zones": zones}


func pic(file: String, tint := "", flip := false) -> PackedByteArray:
	var source := FileAccess.get_file_as_string(PICS % file)
	if tint != "":
		var found := RegEx.create_from_string('height="480" fill="(#\\w+)"').search(source)
		source = source.replace(found.get_string(1), tint)
	var picture := Image.new()
	picture.load_svg_from_string(source)
	if flip:
		picture.flip_x()
	picture.convert(Image.FORMAT_RGB8)
	return picture.save_jpg_to_buffer(0.9)


## Page de resultats d'images deja en cache pour `query`.
func stock_images(query: String, file: String) -> void:
	var found: Array = []
	for i in TINTS.size():
		var url := "https://pics.example/%s/%d" % [file, i]
		Game.slide_images[url] = pic(file, TINTS[i], i % 3 == 2)
		found.append({"url": url, "thumb": "", "title": query})
	desk.browser._cache[Browser.GLOUGLOU_IMAGES + query.uri_encode()] = {"kind": "images", "query": query,
		"images": found, "filtered": true}


func _fill_thumbs(url: String) -> void:
	var entry: Dictionary = desk.browser._cache.get(url, {})
	if entry.get("kind") != "images":
		return
	var buttons := thumbs()
	for i in buttons.size():
		var picture := Image.new()
		picture.load_jpg_from_buffer(Game.slide_images[entry["images"][i]["url"]])
		buttons[i].icon = ImageTexture.create_from_image(picture)


func thumbs() -> Array:
	return desk.browser._page_results._grid.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())


## Cadre net sur `point` du bureau, agrandi `zoom_by` fois, sans jamais sortir de l'ecran.
func close_up(point: Vector2, zoom_by: float, time := 0.0) -> void:
	var offset := (Vector2(960, 540) - point * zoom_by).clamp(Vector2(1920, 1080) * (1.0 - zoom_by), Vector2.ZERO)
	if time <= 0.0:
		layer.scale = Vector2.ONE * zoom_by
		layer.offset = offset
		return
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(layer, ^"scale", Vector2.ONE * zoom_by, time)
	tween.tween_property(layer, ^"offset", offset, time)


## Centre d'un controle (ou fraction `at`) dans les coordonnees du bureau, pour close_up.
func spot(control: Control, at := Vector2(0.5, 0.5)) -> Vector2:
	return control.get_global_transform() * (control.size * at)


## Pareil, en pixels a l'ecran, zoom compris : ou va la souris.
func seen(control: Control, at := Vector2(0.5, 0.5)) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * at)


## Point `at` (0..1) de la zone `index` de la diapositive, a l'ecran.
func on_zone(index: int, at := Vector2(0.5, 0.5)) -> Vector2:
	var rect: Rect2 = Game.slides[0]["zones"][index]["rect"]
	return seen(app._view, rect.position + rect.size * at)


func _mouse(event: InputEventMouse) -> void:
	event.position = _at
	event.global_position = _at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0
	get_viewport().push_input(event)
	_arrow.position = _at - TIP * _arrow.scale


func glide(to: Vector2, time := 0.25) -> void:
	var from := _at
	var t := 0.0
	while t < time:
		t = minf(t + get_process_delta_time(), time)
		var motion := InputEventMouseMotion.new()
		var before := _at
		_at = from.lerp(to, ease(t / time, -2.2))
		motion.relative = _at - before
		_mouse(motion)
		await get_tree().process_frame


func press(down: bool) -> void:
	_down = down
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	_mouse(event)
	_arrow.scale = Vector2.ONE * (1.05 if down else 1.25)


func click(to: Vector2, time := 0.25) -> void:
	await glide(to, time)
	press(true)
	await wait(0.05)
	press(false)
	await get_tree().process_frame


func drag(from: Vector2, to: Vector2, time := 0.4, reach := 0.2) -> void:
	await glide(from, reach)
	press(true)
	await glide(to, time)
	press(false)


## Tape `value` au clavier, dans ce qui a le focus.
func keys(value: String, pause := 0.045) -> void:
	for letter in value:
		var event := InputEventKey.new()
		event.pressed = true
		if letter == "\n":
			event.keycode = KEY_ENTER
		else:
			event.unicode = letter.unicode_at(0)
		get_viewport().push_input(event)
		if not app._view._editor.visible:
			Sfx.play_random("key_type", 3, -10.0)
		await wait(pause)


## Choisit l'entree `index` d'un menu deroulant, a la souris.
func pick(menu: OptionButton, index: int, time := 0.2) -> void:
	await click(seen(menu), time)
	await wait(0.06)
	var popup := menu.get_popup()
	var row := popup.size.y / float(popup.item_count)
	await click(Vector2(popup.position) + Vector2(popup.size.x * 0.4, row * (index + 0.5)), time)


# --- Plans ----------------------------------------------------------------------

const TITLE := Rect2(0.06, 0.07, 0.88, 0.2)
const BODY := Rect2(0.06, 0.33, 0.45, 0.5)


## Du bureau a la diapositive : ouvrir Pointless, le titre, le texte.
func shot_blob() -> void:
	await at_slides("Blobfish")
	var icon: Button = null
	for button: Button in desk._icon_brief.get_parent().find_children("*", "Button", false, false):
		if button.text == "Pointless":
			icon = button
	icon.visible = true
	close_up(spot(icon), 2.2)
	await action()
	await wait(0.3)
	mark("open")
	await click(seen(icon), 0.35)
	close_up(Vector2(960, 540), 1.0, 0.3)
	await wait(0.7)
	close_up(spot(app._view), 1.75)
	mark("title")
	await click(on_zone(0, Vector2(0.7, 0.6)), 0.25)
	await keys("BLOBFISH", 0.07)
	await wait(0.25)
	mark("body")
	await click(on_zone(1, Vector2(0.7, 0.4)), 0.2)
	await keys("- it is a fish\n- it is sad\n- same", 0.04)
	await wait(0.4)


## L'image : Glouglou, un clic, puis de plus en plus grande ; et toutes les couleurs de fond.
func shot_search() -> void:
	await at_slides("Blobfish", page(0, 1, [text(TITLE, "BLOBFISH"), text(BODY, "- it is a fish\n- it is sad\n- same", 1)]))
	stock_images("blobfish", "blobfish")
	close_up(Vector2(960, 540), 1.0)
	await action()
	mark("search")
	await click(seen(app._add_image), 0.3)
	await wait(0.35)
	var home: PageHome = desk.browser._page_home
	close_up(spot(home._query), 2.0)
	mark("query")
	await click(seen(home._query), 0.2)
	await keys("blobfish", 0.05)
	await click(seen(home._images_button), 0.25)
	await wait(0.2)
	close_up(spot(desk.browser._page_results._grid, Vector2(0.5, 0.4)), 1.7)
	mark("grid")
	await glide(seen(thumbs()[5]), 0.25)
	await glide(seen(thumbs()[2]), 0.25)
	await click(seen(thumbs()[0]), 0.25)
	await wait(0.2)
	close_up(spot(app._view), 1.6)
	await wait(0.2)
	mark("drop")
	await drag(on_zone(2), seen(app._view, Vector2(0.75, 0.6)), 0.35)
	mark("resize")
	await drag(on_zone(2, Vector2.ONE), seen(app._view, Vector2(1.0, 1.0)), 0.3)
	await drag(on_zone(2), seen(app._view, Vector2(0.45, 0.45)), 0.3)
	await drag(on_zone(2, Vector2.ONE), seen(app._view, Vector2(1.0, 1.0)), 0.4)
	mark("huge")
	await wait(0.5)
	app._view.select(-1)
	close_up(spot(app._view, Vector2(0.8, 0.4)), 1.6)
	await glide(seen(app._swatches[0]), 0.2)
	mark("colors")
	for i: int in [4, 2, 5, 3, 1, 4, 5]:
		await click(seen(app._swatches[i]), 0.1)
		await wait(0.04)
	await wait(0.5)


## Le bouton Preview : la diapositive entre en tournant, l'image tombe.
func shot_preview() -> void:
	await at_slides("Blobfish", page(5, 4, [text(TITLE, "BLOBFISH", 3, 1, 0, 2), text(BODY, "- it is a fish\n- it is sad\n- same", 1, 0, 0, 1), image("blobfish", Rect2(0.4, 0.3, 0.55, 0.66), 1, 6)]))
	close_up(spot(app._view, Vector2(0.6, 0.45)), 1.5)
	await glide(seen(app._play), 0.1)
	await action()
	mark("preview")
	await click(seen(app._play), 0.05)
	await wait(2.4)


## Deux titres ecrits en grand, puis leur effet : la guerre des emeus, et la soupe.
func shot_titles() -> void:
	await at_slides("Emu War", page(3, 2, [text(Rect2(0.04, 0.05, 0.92, 0.2), "", 3), text(Rect2(0.04, 0.3, 0.4, 0.5), "EMUS  1\nARMY  0", 2), image("emu", Rect2(0.46, 0.27, 0.5, 0.67))]))
	close_up(spot(app._view), 1.75)
	await action()
	mark("emu")
	await click(on_zone(0, Vector2(0.95, 0.85)), 0.2)
	await keys("WE LOST TO BIRDS", 0.05)
	await wait(0.3)
	close_up(spot(app._view, Vector2(0.8, 0.45)), 1.6)
	mark("emu_effect")
	await pick(app._effect, 2)
	await wait(1.0)
	await at_slides("Is soup a drink?", page(4, 3, [text(Rect2(0.04, 0.05, 0.92, 0.2), "", 3), image("soup", Rect2(0.05, 0.3, 0.5, 0.67)), text(Rect2(0.6, 0.45, 0.36, 0.4), "YES", 3)]))
	close_up(spot(app._view), 1.75)
	mark("soup")
	await click(on_zone(0, Vector2(0.95, 0.85)), 0.2)
	await keys("IS SOUP A DRINK?", 0.05)
	await wait(0.3)
	close_up(spot(app._view, Vector2(0.8, 0.45)), 1.6)
	mark("soup_effect")
	await click(on_zone(2, Vector2(0.4, 0.3)), 0.2)
	await pick(app._effect, 5)
	await wait(0.5)
	mark("soup_rainbow")
	await click(on_zone(0, Vector2(0.4, 0.4)), 0.2)
	await pick(app._effect, 3)
	await wait(1.2)


## Les entrees : la meme lampe arrive de toutes les facons possibles. Puis le fax.
func shot_entrances() -> void:
	await at_slides("Mothman", page(1, 4, [text(Rect2(0.04, 0.06, 0.92, 0.2), "", 3), image("mothman", Rect2(0.2, 0.3, 0.5, 0.67))]))
	close_up(spot(app._view), 1.75)
	await action()
	mark("moth")
	await click(on_zone(0, Vector2(0.95, 0.85)), 0.2)
	await keys("HE WANTS LAMP", 0.05)
	await wait(0.4)
	close_up(spot(app._view, Vector2(0.8, 0.5)), 1.6)
	await click(on_zone(1), 0.2)
	for step: Array in [["spin", 5], ["fall", 6], ["pop", 4], ["fly", 2]]:
		mark(step[0])
		await pick(app._entrance, step[1], 0.14)
		await wait(0.9)
	await at_slides("Haunted fax machines", page(5, 4, [text(Rect2(0.04, 0.05, 0.92, 0.2), "", 3), image("fax", Rect2(0.48, 0.28, 0.48, 0.64)), text(Rect2(0.04, 0.35, 0.42, 0.3), "IT PRINTS SCREAMS", 2, 2)]))
	close_up(spot(app._view), 1.75)
	mark("fax")
	await click(on_zone(0, Vector2(0.95, 0.85)), 0.2)
	await keys("HAUNTED FAX", 0.06)
	await wait(0.5)


## La meme image tiree par trois personnes (mode equipes), puis les pop-ups du larpeur.
func shot_chaos() -> void:
	var slide := page(4, 4, [text(TITLE, "BLOBFISH", 3, 1), text(BODY, "- it is a fish\n- it is sad\n- same"), image("blobfish", Rect2(0.45, 0.3, 0.4, 0.53))])
	await at_slides("Blobfish", slide)
	close_up(spot(app._view), 1.7)
	await glide(on_zone(2), 0.1)
	await action()
	mark("team")
	var view := app._view
	var screen := desk._screen
	for i in 100:
		var turn := i * 0.11
		var rect := Rect2(0.3 + 0.22 * sin(turn * 1.9), 0.24 + 0.16 * cos(turn * 2.7), 0.4, 0.53)
		slide["zones"][2]["rect"] = SlideDeck.clamp_rect(rect)
		view._place(2)
		view._overlay.queue_redraw()
		for mate: Array in [[4, Vector2(0.1, 0.15)], [7, Vector2(0.85, 0.2)], [3, Vector2(0.4, 0.9)]]:
			var point := view.get_global_transform() * (view.size * (rect.position + rect.size * (mate[1] as Vector2)))
			desk._show_team_cursor(mate[0], (screen.get_global_transform().affine_inverse() * point) / screen.size)
		await get_tree().process_frame
	desk._clear_team_cursors()
	close_up(Vector2(960, 540), 1.0)
	await glide(Vector2(1000, 600), 0.1)
	await wait(0.2)
	mark("popups")
	Game.hack_received.emit(&"popup_storm", 3)
	for i in 5:
		await glide(Vector2(960, 540) + Vector2(randf_range(-380, 380), randf_range(-240, 240)), 0.3)
	await wait(0.6)


## Les dernieres secondes : le chrono rouge, un titre tape trop vite, Ready.
func shot_panic() -> void:
	await at_slides("Blobfish", page(4, 4, [text(TITLE, "", 3), text(BODY, "- it is a fish\n- it is sad\n- same"), image("blobfish", Rect2(0.45, 0.3, 0.4, 0.53))]))
	Game.time_left = 6.4
	await action()
	close_up(Vector2(960, 1080), 1.9)
	mark("clock")
	await wait(1.5)
	close_up(spot(app._view), 1.75)
	mark("panic")
	await click(on_zone(0, Vector2(0.95, 0.85)), 0.12)
	await keys("BOLBFISH!!", 0.03)
	await wait(0.4)
	close_up(Vector2(960, 1080), 2.2)
	mark("ready")
	await click(seen(desk._ready_button), 0.25)
	await wait(0.6)


## Le resultat, sur l'ecran geant : la diapositive arrive en tournant, puis l'image tombe dessus.
func shot_slide_stage() -> void:
	Game.rules.slides = true
	await on_stage(false, 3, SPEAKER, false)
	names(false)
	var blobfish := image("blobfish", Rect2(0.36, 0.24, 0.6, 0.72), 1, 6)
	blobfish["jpg"] = pic("blobfish")
	for id: int in [1, 3, 4]:
		who(id).hide()
	for stand: Node3D in room._stands:
		stand.hide()
	frame(Vector3(-1.6, 2.1, -3.4), Vector3(0.5, 4.9, 8.3), 60)
	await action()
	mark("stage")
	Game._rpc_talk_slides([page(4, 4, [text(TITLE, "BLOBFISH", 3, 1), text(BODY, "- it is a fish\n- it is sad\n- same"), blobfish])])
	move(Vector3(-0.6, 2.4, -2.4), Vector3(1.1, 5.7, 8.3), 54, 5.0)
	await wait(3 * 60.0 / 126.0)  # trois temps de la musique du montage
	mark("stage_drop")
	Game._rpc_turn_slide(0, 1)
	Sfx.play("thud_soft")
	await wait(0.3)
	for i in 8:
		room._crowd.cheer(90)
		await wait(0.35)

