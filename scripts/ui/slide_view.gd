class_name SlideView
extends Control
## Une diapositive de SlideDeck a l'ecran : son fond et ses zones (texte, image), chacune a sa
## place en fraction de la vue. Sert a l'ecran geant pendant l'expose et, `editable`, de plan
## de travail a l'application Pointless : clic sur une zone pour la choisir, glisser pour la
## deplacer, glisser sa poignee (coin en bas a droite) pour la redimensionner ; clic sur une
## zone de texte deja choisie (ou vide) pour ecrire dedans, a sa place (Echap pour finir).
## Pendant l'expose, les zones apparaissent clic apres clic (leur "step", voir set_build),
## chacune avec son entree (Fade, Fly in...).
## Tailles de texte a l'echelle de la hauteur de la vue. Le texte du joueur passe par le filtre
## de gros mots, et ses "[" ne deviennent jamais du BBCode (SlideDeck.bbcode).

## (editable) Zone choisie (-1 : aucune).
signal zone_selected(index: int)
## (editable) Zone deplacee ou redimensionnee, a la fin du geste (son "rect" est deja a jour).
signal zone_moved(index: int)
## (editable) Texte tape dans la zone `index`.
signal text_edited(index: int, text: String)

const HANDLE := 16.0
const ACCENT := Color("D9481C")
## Les zones du debut attendent un peu que la transition de la diapositive passe.
const ENTER_DELAY := 0.35
## Le TextEdit garde une marge a droite (wrap_right_offset, curseur) : un peu plus large, il
## passe a la ligne au meme mot que la zone une fois ecrite.
const EDITOR_WRAP_MARGIN := 24.0

## Plan de travail de l'editeur : contours des zones, zone choisie, numero de son clic,
## glisser a la souris, zones de texte vides montrees en gris.
var editable := false:
	set(value):
		editable = value
		mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
var selected := -1

var _slide: Dictionary = {}
## Clics de l'orateur deja faits sur cette diapositive (-1 : toutes les zones, dans l'editeur).
var _build := -1
var _page := Panel.new()
var _style := StyleBoxFlat.new()
var _zones: Array[Control] = []
var _zone_tweens: Array[Tween] = []
## Decalage vertical de chaque zone pendant son entree (Fly in, Fall), en fraction de la hauteur :
## relatif a sa place, il reste juste si la vue change de taille en route.
var _drops: Array[float] = []
var _overlay := Control.new()
var _tween: Tween
var _drag := ""  ## "", "move" ou "resize"
var _drag_from := Vector2.ZERO
var _rect_from := Rect2()
## Clic sur une zone deja choisie : s'il ne la deplace pas, on ecrit dedans.
var _was_selected := false
## Ecriture dans une zone de texte, a sa place (-1 : aucune).
var _editing := -1
var _editor := TextEdit.new()


func _init() -> void:
	add_to_group(&"keep_colors")  # les fonds et textes sont choisis par le joueur (voir DarkMode)
	clip_contents = true
	editable = false
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # texte des joueurs
	_page.add_theme_stylebox_override("panel", _style)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_frames)
	_page.add_child(_overlay)
	_editor.visible = false
	_editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_editor.scroll_fit_content_height = true  # grandit avec le texte, comme les zones (qui ne coupent pas)
	_editor.context_menu_enabled = false  # pas de copier-coller, comme le bloc-notes
	_editor.middle_mouse_paste_enabled = false
	for state in ["normal", "focus", "read_only"]:
		_editor.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_editor.add_theme_color_override("caret_color", ACCENT)
	_editor.add_theme_constant_override("line_spacing", 0)
	_editor.text_changed.connect(_on_editor_changed)
	_editor.focus_exited.connect(stop_editing)
	_editor.gui_input.connect(_on_editor_input)
	_page.add_child(_editor)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_page.pivot_offset = size / 2.0
		_layout()


## `slide` : une diapositive de SlideDeck. `textures` : l'image de chaque zone, dans l'ordre
## (null pour une zone de texte). `animate` : joue sa transition d'entree, puis l'entree des
## zones du debut. `build` : clics deja faits (-1 : tout montrer).
func show_slide(slide: Dictionary, textures: Array, animate: bool, build := -1) -> void:
	_slide = slide
	_build = build
	for zone in _zones:
		zone.queue_free()
	_zones.clear()
	_zone_tweens.clear()
	_drops.clear()
	var zones: Array = slide.get("zones", [])
	selected = selected if selected < zones.size() else -1
	_style.bg_color = SlideDeck.BACKGROUNDS[clampi(int(slide.get("bg", 0)), 0, SlideDeck.BACKGROUNDS.size() - 1)]
	var ink := SlideDeck.text_color(int(slide.get("bg", 0)))
	for i in zones.size():
		var zone: Dictionary = zones[i]
		var node: Control
		if zone["kind"] == "image":
			var picture := TextureRect.new()
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.texture = textures[i] if i < textures.size() else null
			node = picture
		else:
			var label := RichTextLabel.new()
			label.bbcode_enabled = true
			label.scroll_active = false
			label.clip_contents = false  # un texte trop long deborde de sa zone, comme dans un vrai logiciel
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var text := Game.clean_text(str(zone["text"]))
			var weight := 800 if int(zone["size"]) >= 2 else 500
			label.add_theme_font_override("normal_font", Office.font(weight))
			label.add_theme_color_override("default_color", ink)
			label.text = SlideDeck.bbcode(text, int(zone["effect"]))
			if text.is_empty() and editable:
				label.text = tr("Click to add text")
				label.add_theme_color_override("default_color", Color(ink, 0.35))
			node = label
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.visible = _revealed(i)
		_page.add_child(node)
		_zones.append(node)
		_zone_tweens.append(null)
		_drops.append(0.0)
	_page.move_child(_editor, -1)
	_page.move_child(_overlay, -1)
	if _editing >= 0 and (_editing >= zones.size() or zones[_editing]["kind"] != "text"):
		stop_editing()
	elif _editing >= 0:
		_zones[_editing].visible = false
		if _editor.text != str(zones[_editing]["text"]):  # change par un coequipier
			var line := _editor.get_caret_line()
			var column := _editor.get_caret_column()
			_editor.text = str(zones[_editing]["text"])
			_editor.set_caret_line(mini(line, _editor.get_line_count() - 1))
			_editor.set_caret_column(column)
	_layout()
	_animate(animate)


## Montre les zones des `build` premiers clics. Celles qui arrivent jouent leur entree si `animate`.
func set_build(build: int, animate: bool) -> void:
	_build = build
	for i in _zones.size():
		var arriving := _revealed(i) and not _zones[i].visible
		_zones[i].visible = _revealed(i)
		if arriving and animate:
			_enter(i, 0.0)
		elif not _zones[i].visible:
			_reset_zone(i)  # une entree interrompue ne la laisse pas a moitie transparente


## (editeur) Rejoue l'entree de la zone `index`.
func play_entrance(index: int) -> void:
	if index >= 0 and index < _zones.size():
		_enter(index, 0.0)


func _revealed(index: int) -> bool:
	return _build < 0 or int(_slide["zones"][index].get("step", 0)) <= _build


func _layout() -> void:
	var zones: Array = _slide.get("zones", [])
	for i in mini(_zones.size(), zones.size()):
		_place(i)
	_overlay.queue_redraw()


func _place(index: int) -> void:
	var zone: Dictionary = _slide["zones"][index]
	var node := _zones[index]
	var rect := _pixels(zone["rect"])
	node.position = rect.position + Vector2(0.0, _drops[index] * size.y)
	node.size = rect.size
	node.pivot_offset = rect.size / 2.0
	if node is RichTextLabel:
		var scale_index := clampi(int(zone["size"]), 0, SlideDeck.SIZE_SCALE.size() - 1)
		node.add_theme_font_size_override("normal_font_size", maxi(roundi(size.y * SlideDeck.SIZE_SCALE[scale_index]), 6))
	if index == _editing:
		_editor.position = rect.position
		_editor.size = rect.size + Vector2(EDITOR_WRAP_MARGIN, 0.0)
		var scale_index := clampi(int(zone["size"]), 0, SlideDeck.SIZE_SCALE.size() - 1)
		_editor.add_theme_font_override("font", Office.font(800 if scale_index >= 2 else 500))
		_editor.add_theme_font_size_override("font_size", maxi(roundi(size.y * SlideDeck.SIZE_SCALE[scale_index]), 6))
		_editor.add_theme_color_override("font_color", SlideDeck.text_color(int(_slide.get("bg", 0))))


func _pixels(rect: Rect2) -> Rect2:
	return Rect2(rect.position * size, rect.size * size)


func _animate(animate: bool) -> void:
	if _tween != null:
		_tween.kill()
	_page.position = Vector2.ZERO
	_page.scale = Vector2.ONE
	_page.rotation = 0.0
	_page.modulate.a = 1.0
	if not animate or not is_inside_tree():
		return
	var transition := int(_slide.get("transition", 0))
	for i in _zones.size():
		if int(_slide["zones"][i].get("step", 0)) == 0:
			_enter(i, ENTER_DELAY if transition != 0 else 0.0)
	if transition == 0:
		return
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	match transition:
		1:  # Fade
			_page.modulate.a = 0.0
			_tween.tween_property(_page, "modulate:a", 1.0, 0.5)
		2:  # Push : arrive par la droite
			_page.position.x = size.x
			_tween.tween_property(_page, "position:x", 0.0, 0.55)
		3:  # Zoom
			_page.scale = Vector2.ONE * 0.2
			_page.modulate.a = 0.0
			_tween.tween_property(_page, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK)
			_tween.tween_property(_page, "modulate:a", 1.0, 0.25)
		4:  # Spin
			_page.rotation = -TAU
			_page.scale = Vector2.ONE * 0.1
			_tween.tween_property(_page, "rotation", 0.0, 0.8)
			_tween.tween_property(_page, "scale", Vector2.ONE, 0.8)


## Entree de la zone `index` (son "enter") apres `delay` secondes, et l'ecriture lettre a
## lettre de l'effet Typewriter.
func _enter(index: int, delay: float) -> void:
	_reset_zone(index)
	var zone: Dictionary = _slide["zones"][index]
	var node := _zones[index]
	var entrance := int(zone.get("enter", 0))
	var typewriter := node is RichTextLabel and int(zone.get("effect", 0)) == SlideDeck.TYPEWRITER
	if (entrance == 0 and not typewriter) or not is_inside_tree():
		return
	var tween := node.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_zone_tweens[index] = tween
	match entrance:
		1:  # Fade
			node.modulate.a = 0.0
			tween.tween_property(node, "modulate:a", 1.0, 0.45).set_delay(delay)
		2:  # Fly in : monte du bas de la diapositive
			var rect: Rect2 = zone["rect"]
			_drop(1.0 - rect.position.y, index)
			tween.tween_method(_drop.bind(index), 1.0 - rect.position.y, 0.0, 0.55).set_delay(delay)
		3:  # Zoom
			node.scale = Vector2.ONE * 0.3
			node.modulate.a = 0.0
			tween.tween_property(node, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_delay(delay)
			tween.tween_property(node, "modulate:a", 1.0, 0.25).set_delay(delay)
		4:  # Pop
			node.scale = Vector2.ONE * 0.01  # pas 0 : une echelle nulle n'a pas d'inverse
			tween.tween_property(node, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_ELASTIC).set_delay(delay)
		5:  # Spin
			node.rotation = -TAU
			node.scale = Vector2.ONE * 0.2
			tween.tween_property(node, "rotation", 0.0, 0.7).set_delay(delay)
			tween.tween_property(node, "scale", Vector2.ONE, 0.7).set_delay(delay)
		6:  # Fall : tombe du haut et rebondit
			var rect: Rect2 = zone["rect"]
			_drop(-rect.end.y, index)
			tween.tween_method(_drop.bind(index), -rect.end.y, 0.0, 0.8).set_trans(Tween.TRANS_BOUNCE).set_delay(delay)
	if typewriter:
		var label := node as RichTextLabel
		label.visible_ratio = 0.0
		var seconds := clampf(label.get_parsed_text().length() / 30.0, 0.3, 4.0)
		tween.tween_property(label, "visible_ratio", 1.0, seconds).set_trans(Tween.TRANS_LINEAR).set_delay(delay)


func _reset_zone(index: int) -> void:
	if _zone_tweens[index] != null:
		_zone_tweens[index].kill()
		_zone_tweens[index] = null
	var node := _zones[index]
	node.scale = Vector2.ONE
	node.rotation = 0.0
	node.modulate.a = 1.0
	if node is RichTextLabel:
		(node as RichTextLabel).visible_ratio = 1.0
	_drops[index] = 0.0
	_place(index)


func _drop(offset: float, index: int) -> void:
	_drops[index] = offset
	var rect: Rect2 = _slide["zones"][index]["rect"]
	_zones[index].position.y = (rect.position.y + offset) * size.y


# =============================================================================
# Plan de travail (editable)
# =============================================================================

func select(index: int) -> void:
	if index != _editing:
		stop_editing()
	selected = index
	_overlay.queue_redraw()
	zone_selected.emit(index)


## Ecrit dans la zone de texte `index`, a sa place sur la diapositive (curseur a la fin).
func edit_zone(index: int) -> void:
	var zones: Array = _slide.get("zones", [])
	if not editable or index < 0 or index >= mini(zones.size(), _zones.size()) or zones[index]["kind"] != "text":
		return
	_editing = index
	selected = index
	_editor.text = str(zones[index]["text"])
	_editor.placeholder_text = tr("Click to add text")
	_editor.visible = true
	_zones[index].visible = false
	_place(index)
	_editor.grab_focus()
	_editor.set_caret_line(_editor.get_line_count() - 1)
	_editor.set_caret_column(_editor.get_line(_editor.get_line_count() - 1).length())
	_overlay.queue_redraw()


func stop_editing() -> void:
	if _editing < 0:
		return
	var index := _editing
	_editing = -1  # avant de cacher : la perte du focus nous rappelle
	_editor.visible = false
	if index < mini(_zones.size(), (_slide.get("zones", []) as Array).size()):
		_zones[index].visible = _revealed(index)


func _on_editor_changed() -> void:
	if _editor.text.length() > SlideDeck.MAX_TEXT:
		_editor.text = _editor.text.left(SlideDeck.MAX_TEXT)
		_editor.set_caret_line(_editor.get_line_count() - 1)
		_editor.set_caret_column(_editor.get_line(_editor.get_line_count() - 1).length())
	if _editing >= 0:
		text_edited.emit(_editing, _editor.text)


func _on_editor_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_copy") or event.is_action_pressed(&"ui_cut") or event.is_action_pressed(&"ui_paste"):
		_editor.accept_event()
	elif event.is_action_pressed(&"ui_cancel"):
		_editor.accept_event()
		stop_editing()


func _draw_frames() -> void:
	if not editable:
		return
	var zones: Array = _slide.get("zones", [])
	var grey := Color(0.5, 0.5, 0.5, 0.6)
	for i in zones.size():
		var rect := _pixels(zones[i]["rect"])
		if i == selected:
			_overlay.draw_rect(rect, ACCENT, false, 2.0)
			_overlay.draw_rect(_handle(rect), ACCENT)
		else:
			var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
			for c in 4:
				_overlay.draw_dashed_line(corners[c], corners[(c + 1) % 4], grey, 1.0, 6.0)
		# Numero du clic qui la montre pendant l'expose, comme les animations d'un vrai logiciel.
		var step := int(zones[i].get("step", 0))
		if step > 0:
			var center := rect.position + Vector2(11, 11)
			_overlay.draw_circle(center, 10.0, ACCENT)
			_overlay.draw_string(Office.font(800), center + Vector2(-10, 5), str(step), HORIZONTAL_ALIGNMENT_CENTER, 20.0, 13, Color.WHITE)


func _handle(rect: Rect2) -> Rect2:
	return Rect2(rect.end - Vector2.ONE * HANDLE * 0.75, Vector2.ONE * HANDLE)


## Zone visible sous la souris, celle de devant d'abord (-1 : aucune).
func _zone_at(at: Vector2) -> int:
	var zones: Array = _slide.get("zones", [])
	for i in range(mini(zones.size(), _zones.size()) - 1, -1, -1):
		if _zones[i].visible and _pixels(zones[i]["rect"]).has_point(at):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if not editable or size.x <= 0.0 or size.y <= 0.0 or not event is InputEventMouse:
		return
	var at := (event as InputEventMouse).position
	var zones: Array = _slide.get("zones", [])
	var on_handle := selected >= 0 and _handle(_pixels(zones[selected]["rect"])).grow(4.0).has_point(at)
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.is_pressed():
			stop_editing()  # le clic tombe hors de la zone en cours d'ecriture
			if on_handle:
				_drag = "resize"
			else:
				var hit := _zone_at(at)
				_was_selected = hit >= 0 and hit == selected
				select(hit)
				_drag = "move" if selected >= 0 else ""
			_drag_from = at
			_rect_from = zones[selected]["rect"] if selected >= 0 else Rect2()
		elif not _drag.is_empty():
			var clicked := _drag == "move" and at.distance_to(_drag_from) < 4.0
			_drag = ""
			if not clicked:
				zone_moved.emit(selected)
				return
			zones[selected]["rect"] = _rect_from  # un clic, pas un deplacement : la zone ne bouge pas d'un pixel
			_place(selected)
			if _was_selected or str(zones[selected].get("text", "x")).is_empty():
				edit_zone(selected)
	elif event is InputEventMouseMotion:
		if _drag.is_empty():
			mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE if on_handle \
				else (Control.CURSOR_MOVE if _zone_at(at) >= 0 else Control.CURSOR_ARROW)
			return
		var moved := (at - _drag_from) / size
		var rect := _rect_from
		if _drag == "move":
			rect.position += moved
		else:
			rect.size += moved
			rect.size = rect.size.min(Vector2.ONE - rect.position)
		zones[selected]["rect"] = SlideDeck.clamp_rect(rect)
		_place(selected)
		_overlay.queue_redraw()
