class_name SlidesApp
extends VBoxContainer
## Application Pointless du bureau : le joueur prepare les diapositives de son expose.
## Mise en page la plus simple possible :
##   - en haut, les actions : ajouter du texte, ajouter une image (ouvre Glouglou), apercu, aide ;
##   - a gauche, les diapositives (nouvelle, supprimer) ;
##   - au milieu, la diapositive (SlideView editable) : chaque zone (texte ou image) se place
##     et se redimensionne a la souris, et on ecrit directement dans les zones de texte ;
##   - a droite, un seul panneau d'options, celles de ce qui est choisi : la diapositive (fond,
##     transition, ordre d'apparition) quand rien ne l'est, sinon la zone (taille et animation
##     du texte, quand elle apparait pendant l'expose, son entree, la supprimer) ;
##   - en bas, la barre d'etat.
## Les images viennent du navigateur (bouton "Search images" de Glouglou, puis clic sur une
## vignette : add_image). Le diaporama vit dans Game.slides (images : Game.slide_images), pour l'expose.
## Pas de copier-coller, comme le bloc-notes : on ne recopie pas une page entiere (SlideView).

## Le joueur a change le diaporama (Desktop le partage avec ses coequipiers).
signal edited
## "Add image" : Desktop ouvre Glouglou, ou l'on cherche des images.
signal image_search_requested
## "Help" : Desktop ouvre l'aide sur Pointless.
signal help_requested

const HINT := "Click a text box to type in it. Images: click Search images on Glouglou, then click one."
const SWATCH := Vector2(28, 28)
const TOOL_FONT := 15
const PANEL_WIDTH := 260
## (larpeur, mode diapos) Adresse de l'image de son sujet dans Game.slide_images : pas une
## vraie adresse, l'image vient de l'hote (Game.larper_slide_image).
const LARPER_IMAGE := "larper://subject"

var _current := 0
var _refreshing := false
## Change a chaque _refresh : l'apercu clic par clic en cours s'arrete.
var _preview_token := 0
## Ce que montre la liste d'ordre d'apparition : refaite seulement si ca change (pas a chaque touche).
var _order_shown := ""
var _textures: Dictionary = {}  ## adresse -> texture du plan de travail
var _web := WebClient.new()

var _list := ItemList.new()
var _new_button := Office.button("New slide")
var _delete_slide := Office.button("Delete slide")
var _add_text := Office.button("Add text")
var _add_image := Office.button("Add image")
var _play := Office.button("Preview")
var _help := Office.button("Help")
var _view := SlideView.new()
var _status := Office.label("", 14, 500, Office.GREY)
# Panneau d'options
var _panel_title := Office.label("", 18, 800, Office.INK)
var _slide_options := Office.vbox(14)
var _swatches: Array[Button] = []
var _transition := OptionButton.new()
var _order := Office.vbox(6)
var _zone_options := Office.vbox(14)
var _text_options := Office.vbox(14)
var _size := OptionButton.new()
var _effect := OptionButton.new()
var _appears := OptionButton.new()
var _entrance := OptionButton.new()
var _delete_zone := Office.button("Delete")
var _back := Office.button("Slide options")


func _ready() -> void:
	add_child(_web)
	_build()
	Game.brief_changed.connect(_refresh.bind(false))  # nouvelle manche : nouveau diaporama
	Game.larper_slide_image_changed.connect(_place_larper_image)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_refresh(false))
	_refresh(false)


func _build() -> void:
	add_theme_constant_override("separation", 10)
	var toolbar := Office.hbox(8)
	_add_text.pressed.connect(_add_text_zone)
	_add_image.pressed.connect(image_search_requested.emit)
	_play.pressed.connect(_preview)
	_help.pressed.connect(help_requested.emit)
	for node: Control in [_tool(_add_text), _tool(_add_image), Office.spacer(), _tool(_play), _tool(_help)]:
		toolbar.add_child(node)
	add_child(toolbar)
	var body := Office.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)

	# Diapositives
	var left := Office.vbox(8)
	left.custom_minimum_size.x = 170
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # textes des joueurs
	_list.focus_mode = Control.FOCUS_NONE
	_list.item_selected.connect(func(index: int) -> void:
		_view.stop_editing()
		_current = index
		_view.selected = -1
		_refresh(true))
	_new_button.pressed.connect(_add_slide)
	_delete_slide.pressed.connect(_remove_slide)
	for node: Control in [_list, _tool(_new_button), _tool(_delete_slide)]:
		left.add_child(node)
	body.add_child(left)
	left.visible = SlideDeck.MAX_SLIDES > 1  # une seule diapositive : pas de liste

	# Diapositive, a la forme de la partie blanche de l'ecran geant, au milieu d'un plan de travail gris.
	var frame := AspectRatioContainer.new()
	frame.ratio = SlideDeck.ASPECT
	var border := Office.panel(Office.box(Office.WHITE, 4, Office.BORDER, 2, Vector2(2, 2)))
	_view.editable = true
	_view.zone_selected.connect(func(_index: int) -> void: _refresh(false))
	_view.zone_moved.connect(func(_index: int) -> void: edited.emit())
	_view.text_edited.connect(_edit_text)
	border.add_child(_view)
	frame.add_child(border)
	var workspace := Office.panel(Office.box(Color("E9EBEF"), 6, Color.TRANSPARENT, 0, Vector2(14, 14)))
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.add_child(frame)
	body.add_child(workspace)

	body.add_child(_build_panel())

	# Barre d'etat
	var status_bar := Office.panel(Office.box(Office.PANEL, 6, Office.RULE_LIGHT, 1, Vector2(10, 4)))
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # pas de retour a la ligne : il agrandissait la fenetre
	_status.custom_minimum_size.x = 1
	_status.text = HINT
	status_bar.add_child(_status)
	add_child(status_bar)


## Panneau d'options de ce qui est choisi : la diapositive, ou une zone.
func _build_panel() -> Control:
	var panel := Office.panel(Office.box(Office.WHITE, 8, Office.RULE, 1, Vector2(14, 12)))
	panel.custom_minimum_size.x = PANEL_WIDTH
	var box := Office.vbox(14)
	panel.add_child(box)
	box.add_child(_panel_title)

	# Diapositive (rien de choisi)
	var swatch_row := Office.hbox(6)
	for i in SlideDeck.BACKGROUNDS.size():
		var swatch := Button.new()
		swatch.custom_minimum_size = SWATCH
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		swatch.pressed.connect(func() -> void: _edit_slide("bg", i))
		swatch.add_to_group(&"keep_colors")
		_swatches.append(swatch)
		swatch_row.add_child(swatch)
	_field(_slide_options, "Background", swatch_row)
	_fill_menu(_transition, SlideDeck.TRANSITIONS, func(index: int) -> void: _edit_slide("transition", index, true))
	_field(_slide_options, "Transition", _transition)
	var order := Office.vbox(6)
	var hint := Office.label("Each click during your talk shows the next step.", 13, 500, Office.GREY)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = PANEL_WIDTH - 28  # largeur du panneau : a 0, une lettre par ligne etirait la fenetre sous la barre des taches
	order.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_order.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_order)
	order.add_child(scroll)
	order.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field(_slide_options, "Reveal order", order).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slide_options.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_slide_options)

	# Zone choisie
	_fill_menu(_size, SlideDeck.SIZES, func(index: int) -> void: _edit_zone("size", index))
	_field(_text_options, "Size", _size)
	_fill_menu(_effect, SlideDeck.EFFECTS, func(index: int) -> void: _edit_zone("effect", index, true))
	_field(_text_options, "Effect", _effect)
	_zone_options.add_child(_text_options)
	_fill_menu(_appears, [], func(step: int) -> void: _set_step(_view.selected, step))
	_field(_zone_options, "Appears", _appears)
	_fill_menu(_entrance, SlideDeck.ENTRANCES, func(index: int) -> void: _set_entrance(_view.selected, index))
	_field(_zone_options, "Entrance", _entrance)
	_delete_zone.pressed.connect(_remove_zone)
	_zone_options.add_child(_tool(_delete_zone))
	_zone_options.add_child(Office.spacer())
	_back.pressed.connect(func() -> void: _view.select(-1))
	_zone_options.add_child(_tool(_back))
	_zone_options.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_zone_options)
	return panel


## Libelle au-dessus de son reglage, dans le panneau d'options.
func _field(parent: Control, title: String, control: Control) -> VBoxContainer:
	var field := Office.vbox(6)
	field.add_child(Office.label(title, 14, 700, Office.MUTED))
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_child(control)
	parent.add_child(field)
	return field


## Bouton ou menu a la taille de la barre d'outils.
func _tool(control: Control) -> Control:
	control.add_theme_font_size_override("font_size", TOOL_FONT)
	return control


func _fill_menu(menu: OptionButton, items: Array, chosen: Callable) -> void:
	for item: String in items:
		menu.add_item(item)
	menu.focus_mode = Control.FOCUS_NONE
	menu.item_selected.connect(chosen)
	_tool(menu)


## Le diaporama, jamais vide : il y a toujours une diapositive a remplir.
func _deck() -> Array:
	if Game.slides.is_empty():
		Game.slides.append(SlideDeck.new_slide())
	return Game.slides


func _slide() -> Dictionary:
	return _deck()[_current]


## La zone choisie dans le plan de travail, ou {}.
func _zone() -> Dictionary:
	var zones: Array = _slide()["zones"]
	return zones[_view.selected] if _view.selected >= 0 and _view.selected < zones.size() else {}


func _edit_slide(key: String, value: Variant, animate := false) -> void:
	if not _refreshing and _slide()[key] != value:
		_slide()[key] = value
		_changed(animate)


func _edit_zone(key: String, value: Variant, animate := false) -> void:
	var zone := _zone()
	if _refreshing or not zone.has(key) or zone[key] == value:
		return
	zone[key] = value
	_changed(animate)


## Texte tape dans la zone `index`, a sa place sur la diapositive (SlideView).
func _edit_text(index: int, text: String) -> void:
	var zones: Array = _slide()["zones"]
	if index < zones.size() and zones[index]["text"] != text:
		zones[index]["text"] = text
		Sfx.play_random("key_type", 3, -16.0)
		_changed()


func _changed(animate := false) -> void:
	_refresh(animate)
	edited.emit()


func _add_slide() -> void:
	var deck := _deck()
	if deck.size() < SlideDeck.MAX_SLIDES:
		_view.stop_editing()
		_current += 1
		deck.insert(_current, SlideDeck.new_slide())
		_view.selected = -1
		_changed(true)


func _remove_slide() -> void:
	_view.stop_editing()
	_deck().remove_at(_current)
	_current = mini(_current, _deck().size() - 1)
	_view.selected = -1
	_changed()


func _add_text_zone() -> void:
	var zones: Array = _slide()["zones"]
	if zones.size() < SlideDeck.MAX_ZONES:
		zones.append(SlideDeck.text_zone(Rect2(0.25, 0.4, 0.5, 0.2)))
		_view.select(zones.size() - 1)
		_changed()
		_view.edit_zone(zones.size() - 1)  # on ecrit tout de suite dedans


func _remove_zone() -> void:
	if _view.selected >= 0:
		_view.stop_editing()
		(_slide()["zones"] as Array).remove_at(_view.selected)
		SlideDeck.compact_steps(_slide()["zones"])  # son clic ne reste pas vide
		_view.selected = -1
		_changed()


## Quand la zone `index` apparait : 0 avec la diapositive, sinon au clic `step`.
func _set_step(index: int, step: int) -> void:
	var zones: Array = _slide()["zones"]
	if not _refreshing and index >= 0 and zones[index]["step"] != step:
		zones[index]["step"] = step
		SlideDeck.compact_steps(zones)
		_changed()


func _set_entrance(index: int, entrance: int) -> void:
	var zones: Array = _slide()["zones"]
	if not _refreshing and index >= 0 and zones[index]["enter"] != entrance:
		zones[index]["enter"] = entrance
		_changed()
		_view.play_entrance(index)


## Joue la diapositive comme a l'expose : sa transition, puis un clic par seconde.
func _preview() -> void:
	_refresh(false)
	var token := _preview_token
	var slide := _slide()
	_view.show_slide(slide, _zone_textures(slide), true, 0)
	for build in range(1, SlideDeck.builds(slide) + 1):
		await get_tree().create_timer(1.0).timeout
		if token != _preview_token:
			return
		_view.set_build(build, true)


## (larpeur) Il ne connait pas son sujet, mais en voit l'image : elle arrive d'office sur sa
## diapositive (une fois), il ecrit autour (retour du playtest 2026-12).
func _place_larper_image() -> void:
	if not Game.is_larper or Game.larper_slide_image.is_empty():
		return
	Game.slide_images[LARPER_IMAGE] = Game.larper_slide_image
	_textures.erase(LARPER_IMAGE)
	var zones: Array = _deck()[0]["zones"]
	for zone: Dictionary in zones:
		if str(zone.get("image", "")) == LARPER_IMAGE:
			_changed()
			return
	if zones.size() >= SlideDeck.MAX_ZONES:
		zones.remove_at(zones.size() - 1)
	var picture := _texture(LARPER_IMAGE)
	var ratio := float(picture.get_width()) / picture.get_height() if picture != null else 1.0
	zones.append(SlideDeck.image_zone(LARPER_IMAGE, ratio))
	_changed()


func _image_count() -> int:
	var count := 0
	for slide: Dictionary in _deck():
		for zone: Dictionary in slide["zones"]:
			count += 1 if zone["kind"] == "image" else 0
	return count


## Ajoute l'image (cliquee dans les resultats d'images du navigateur) a la diapositive choisie,
## a sa forme. L'image en grand d'abord, sa vignette si le site la refuse.
func add_image(url: String, thumb: String) -> void:
	var slide := _slide()
	if _image_count() >= SlideDeck.MAX_IMAGES or (slide["zones"] as Array).size() >= SlideDeck.MAX_ZONES:
		_status.text = "No more room for images"
		return
	_status.text = "Downloading image..."
	var used := url if await _fetch_image(url) else ""
	if used.is_empty() and not thumb.is_empty() and await _fetch_image(thumb):
		used = thumb
	if used.is_empty():
		_status.text = "Image unavailable, try another one"
		return
	_status.text = HINT
	var picture := _texture(used)
	var zones: Array = slide["zones"]  # la diapositive de depart, meme si le joueur en a choisi une autre entre-temps
	zones.append(SlideDeck.image_zone(used, float(picture.get_width()) / picture.get_height() if picture != null else 1.0))
	if is_same(slide, _slide()):
		_view.selected = zones.size() - 1
	_changed()


## (mode equipes) Le diaporama d'un coequipier remplace le sien ; ses images sont telechargees ici.
func apply_team_deck(deck: Array) -> void:
	Game.slides = deck
	_refresh(false)
	for slide: Dictionary in deck:
		for zone: Dictionary in slide["zones"]:
			var url := str(zone.get("image", ""))
			if not url.is_empty() and not Game.slide_images.has(url) and await _fetch_image(url):
				_refresh(false)


## Telecharge une image une seule fois et la garde en JPEG d'expose (Game.slide_images).
## shortcut: decodee sur le fil principal (petit a-coup sur une tres grande image), a passer dans un thread si ca se sent.
func _fetch_image(url: String) -> bool:
	if Game.slide_images.has(url):
		return true
	if not Browser.is_shareable_url(url):
		return false
	var reply := await _web.fetch(url, 10.0, 8_000_000, "", PackedStringArray([PageBlock.IMAGE_ACCEPT]))
	var image := WebClient.decode_image(reply["body"]) if reply["ok"] else null
	if image == null or image.get_width() < 32 or image.get_height() < 32:
		return false
	var jpg := SubjectImageFetcher.to_jpg(image, SlideDeck.IMAGE_SIDE, SlideDeck.IMAGE_QUALITY)
	if jpg.size() > SlideDeck.MAX_IMAGE_BYTES:
		jpg = SubjectImageFetcher.to_jpg(image, SlideDeck.IMAGE_SIDE * 3 / 4, 0.5)
	if jpg.size() > SlideDeck.MAX_IMAGE_BYTES:
		return false
	Game.slide_images[url] = jpg
	return true


func _texture(url: String) -> Texture2D:
	if url.is_empty() or not Game.slide_images.has(url):
		return null
	if not _textures.has(url):
		var image := Image.new()
		_textures[url] = ImageTexture.create_from_image(image) if image.load_jpg_from_buffer(Game.slide_images[url]) == OK else null
	return _textures[url]


## Remet la liste, le panneau d'options et la diapositive sur le diaporama. `animate` : la
## diapositive joue sa transition.
func _refresh(animate: bool) -> void:
	if not is_node_ready():
		return
	_refreshing = true
	_preview_token += 1
	var deck := _deck()
	_current = clampi(_current, 0, deck.size() - 1)
	_list.clear()
	for i in deck.size():
		_list.add_item("%d. %s" % [i + 1, _first_text(deck[i])])
	_list.select(_current)
	var slide := _slide()
	_view.show_slide(slide, _zone_textures(slide), animate)
	var zone := _zone()
	var kind := str(zone.get("kind", ""))
	_panel_title.text = "Text" if kind == "text" else ("Image" if kind == "image" else "Slide")
	_slide_options.visible = zone.is_empty()
	_zone_options.visible = not zone.is_empty()
	_text_options.visible = kind == "text"
	for i in _swatches.size():
		var chosen := i == int(slide["bg"])
		var style := Office.box(SlideDeck.BACKGROUNDS[i], 6, SlideView.ACCENT if chosen else Office.BORDER, 3 if chosen else 1)
		for state in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(state, style)
	_transition.select(int(slide["transition"]))
	_refresh_order(slide)
	if not zone.is_empty():
		_size.select(int(zone.get("size", 1)))
		_effect.select(int(zone.get("effect", 0)))
		# "With slide", puis un clic de plus que le dernier : de quoi la montrer seule a la fin.
		var clicks := mini(SlideDeck.builds(slide) + 1, SlideDeck.MAX_ZONES)
		if _appears.item_count != clicks + 1:
			_appears.clear()
			_appears.add_item("With slide")
			for click in range(1, clicks + 1):
				_appears.add_item(tr("Click %d") % click)
		_appears.select(int(zone["step"]))
		_entrance.select(int(zone["enter"]))
	_add_text.disabled = (slide["zones"] as Array).size() >= SlideDeck.MAX_ZONES
	# Larpeur sans son PC : pas de navigateur pour chercher des images, il a celle de son sujet.
	_add_image.visible = not (Game.is_larper and not Game.larper_unlocked)
	_new_button.disabled = deck.size() >= SlideDeck.MAX_SLIDES
	_refreshing = false


func _zone_textures(slide: Dictionary) -> Array:
	var textures: Array = []
	for zone: Dictionary in slide["zones"]:
		textures.append(_texture(str(zone.get("image", ""))))
	return textures


## Ordre d'apparition (options de la diapositive) : une ligne par zone, triees par clic. Clic
## sur une ligne : choisit la zone, et ses options disent quand elle apparait.
func _refresh_order(slide: Dictionary) -> void:
	var zones: Array = slide["zones"]
	var rows: Array = []
	for i in zones.size():
		rows.append([int(zones[i]["step"]), i, _zone_name(zones[i])])
	rows.sort()
	var shown := str([rows, TranslationServer.get_locale()])
	if shown == _order_shown:
		return
	_order_shown = shown
	for row in _order.get_children():
		row.visible = false  # liberee plus tard : elle emet peut-etre le signal qui nous a amenes ici
		row.queue_free()
	for entry: Array in rows:
		var index: int = entry[1]
		var row := Office.panel(Office.box(Office.PANEL, 6, Office.RULE_LIGHT, 1, Vector2(8, 6)))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.is_pressed() and event.button_index == MOUSE_BUTTON_LEFT:
				_view.select(index))
		var line := Office.hbox(8)
		var when := Office.label(tr("With slide") if entry[0] == 0 else tr("Click %d") % entry[0], 13, 700, SlideView.ACCENT)
		when.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # deja traduit
		when.custom_minimum_size.x = 74
		line.add_child(when)
		var name := Office.label(entry[2], 14, 600, Office.INK)
		name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # texte du joueur
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.custom_minimum_size.x = 1
		line.add_child(name)
		row.add_child(line)
		_order.add_child(row)


## Nom d'une zone dans la liste d'ordre d'apparition : le debut de son texte, ou ce qu'elle est.
func _zone_name(zone: Dictionary) -> String:
	if zone["kind"] == "image":
		return tr("Image")
	var text := str(zone["text"]).strip_edges().get_slice("\n", 0)
	return text if not text.is_empty() else tr("Text zone")


## Ce que la liste montre d'une diapositive : le debut de son premier texte.
func _first_text(slide: Dictionary) -> String:
	for zone: Dictionary in slide["zones"]:
		var text := str(zone.get("text", "")).strip_edges().get_slice("\n", 0)
		if not text.is_empty():
			return text
	return "..."
