class_name PhoneApps
extends VBoxContainer
## (larpeur) Applis de sabotage de son telephone pendant les exposes, habillees comme la console
## de hack (HackConsole) : Bleep censure l'orateur, Buzz appuie sur le buzzer d'un autre, Swap
## echange les sujets de deux joueurs qui n'ont pas encore parle. Le dock du bas change d'appli, a
## la souris ou avec les touches 1 a 4 (press_key), et montre ce qui reste a utiliser ; dans Notes,
## c'est Phone qui affiche les notes a la place de ces pages.
## Cree par Phone, seulement chez le larpeur.

signal app_changed

## Dans l'ordre du dock et des touches 1 a 4.
enum App { BLEEP, BUZZ, SWAP, NOTES }

## Nom, icone et couleur de chaque appli dans le dock.
const DOCK: Array[Dictionary] = [
	{"name": "Bleep", "icon": preload("res://assets/icons/lucide/volume-2.svg"), "color": Color("#c0392b")},
	{"name": "Buzz", "icon": preload("res://assets/icons/lucide/siren.svg"), "color": Color("#8e44ad")},
	{"name": "Swap", "icon": preload("res://assets/icons/lucide/arrow-right-left.svg"), "color": Color("#16775c")},
	{"name": "Notes", "icon": preload("res://assets/icons/lucide/sticky-note.svg"), "color": Color("#f59a0b")},
]
const USED_ICON := preload("res://assets/icons/lucide/circle-check.svg")
## Fond de l'icone d'une appli deja utilisee pendant la manche.
const USED_COLOR := Color("#3a3f47")
const DOCK_STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed"]
const BLEEP_KEY := &"slot_1"
## Vert de la console de hack, et rouge du bip en cours.
const GREEN := Color(0.3, 1.0, 0.55)
const RED := Color(1.0, 0.3, 0.3)

var app := App.BLEEP
## Telephone sorti (Phone) : range, rien ne tient plus le bip.
var raised := false

var _pages: Array[Control] = []  ## une par App ; null pour Notes
var _page_holder: PanelContainer
var _dock_buttons: Array[Button] = []
var _used_marks: Array[TextureRect] = []  ## coche de chaque icone du dock
var _dock_ring: Control  ## jauge du bip autour de son icone
var _ring_charge := -1.0  ## derniere charge dessinee dans cette jauge
var _bleep_button: Button
var _bleep_gauge: ProgressBar
var _bleep_fill: StyleBoxFlat
var _bleep_asked := false  ## dernier etat demande a l'hote
var _bleep_key_held := false
## Par appli a cible (BUZZ, SWAP) : "list" (boutons des joueurs), "status" (mode d'emploi, ou
## pourquoi elle est bloquee), "hint", "count" (joueurs qu'il faut).
var _pickers: Dictionary = {}
var _picked: Array[int] = []  ## (SWAP) joueurs choisis, un par case
var _swap_slots: Array[Button] = []
var _swap_button: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	_page_holder = PanelContainer.new()
	_page_holder.theme_type_variation = &"TermPanel"
	_page_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE  # molette et clic droit restent a StagePhase
	_page_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_page_holder)
	_pages = [_build_bleep(), _build_picker(App.BUZZ, "Buzz", "Press someone else's buzzer", 1), _build_swap(), null]
	_build_dock()
	Game.buzzers_changed.connect(_refresh_pickers)
	Game.hack_cooldowns_changed.connect(_refresh_pickers)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh_pickers())
	Net.players_changed.connect(_refresh_pickers)
	_refresh_pickers()
	open(app)


func open(new_app: App) -> void:
	app = new_app
	for i in _pages.size():
		if _pages[i] != null:
			_pages[i].visible = i == app
		_dock_buttons[i].set_pressed_no_signal(i == app)
	_page_holder.visible = app != App.NOTES
	size_flags_vertical = Control.SIZE_EXPAND_FILL if app != App.NOTES else Control.SIZE_SHRINK_END
	app_changed.emit()


## Touche 1 a 4 (`slot` de 0 a 3) : ouvre l'appli ; celle du bip censure tant qu'on la tient.
func press_key(slot: int) -> void:
	open(slot as App)
	if slot == App.BLEEP:
		_bleep_key_held = true


func _process(_delta: float) -> void:
	# Interroge a chaque image : telephone range ou appli changee, le bip n'est plus tenu.
	_bleep_key_held = _bleep_key_held and Input.is_action_pressed(BLEEP_KEY)
	var wanted := Game.has_phone_powers() and raised and app == App.BLEEP and (_bleep_button.button_pressed or _bleep_key_held)
	if wanted != _bleep_asked:
		_bleep_asked = wanted
		Game.set_bleep(wanted)
	if not raised:
		return  # range, on ne voit pas la jauge : rien a redessiner
	_bleep_gauge.value = Game.bleep_charge
	var fill := Color(RED if Game.bleeping else GREEN, 0.45)
	if _bleep_fill.bg_color != fill:
		_bleep_fill.bg_color = fill
	if _ring_charge != Game.bleep_charge:
		_ring_charge = Game.bleep_charge
		_dock_ring.queue_redraw()
	_bleep_button.disabled = not _bleep_button.button_pressed and Game.bleep_charge < Game.BLEEP_MIN_CHARGE


# --- Bleep -----------------------------------------------------------------------

## Le bouton est la jauge : plein au depart, il se vide tant qu'on le tient.
func _build_bleep() -> Control:
	var page := _page("Bleep")
	_bleep_button = _term_button("")
	_bleep_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_bleep_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Pas de survol plein vert : il cacherait la jauge.
	for style: StringName in [&"hover", &"pressed", &"hover_pressed"]:
		_bleep_button.add_theme_stylebox_override(style, get_theme_stylebox(&"normal", &"TermButton"))
	page.add_child(_bleep_button)
	_bleep_gauge = ProgressBar.new()
	_bleep_gauge.max_value = 1.0
	_bleep_gauge.step = 0.0
	_bleep_gauge.show_percentage = false
	_bleep_gauge.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_bleep_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bleep_gauge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	_bleep_fill = StyleBoxFlat.new()
	_bleep_fill.set_corner_radius_all(4)
	_bleep_gauge.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_bleep_gauge.add_theme_stylebox_override("fill", _bleep_fill)
	_bleep_button.add_child(_bleep_gauge)
	var icon := TextureRect.new()
	icon.texture = DOCK[App.BLEEP]["icon"]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 90)
	_bleep_button.add_child(icon)
	page.add_child(_term_label("Hold to censor the speaker"))
	return page


# --- Buzz, Swap : choisir des joueurs ------------------------------------------------

## Buzz : un clic sur un joueur suffit. Swap : il remplit une case (_build_swap).
func _build_picker(which: App, title: String, hint: String, count: int) -> Control:
	var page := _page(title)
	var status := _term_label("")
	page.add_child(status)
	var list := GridContainer.new()
	# Deux colonnes pour Swap : ses cases et son bouton prennent la place de trois joueurs.
	list.columns = count
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(list)
	for i in Net.MAX_PLAYERS:
		var button := _player_button()
		button.toggle_mode = which == App.SWAP
		button.pressed.connect(func() -> void:
			var id := int(button.get_meta(&"player"))
			if which == App.SWAP:
				_pick(id)
			else:
				Game.buzz_for(id)
				Sfx.play("hack_send"))
		list.add_child(button)
	_pickers[which] = {"list": list, "status": status, "hint": hint, "count": count}
	return page


## Deux cases "Bob <-> Alice" : un clic sur un joueur remplit la suivante, un clic sur une case la vide.
func _build_swap() -> Control:
	var page := _build_picker(App.SWAP, "Swap subjects", "Swap the subjects of two players. They keep their notes.", 2)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(row)
	page.move_child(row, (_pickers[App.SWAP]["list"] as Control).get_index())
	for i in 2:
		var slot := _player_button()
		slot.alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.custom_minimum_size.y = 60
		slot.pressed.connect(func() -> void:
			_picked.remove_at(i)
			_refresh_pickers())
		row.add_child(slot)
		_swap_slots.append(slot)
	var arrows := TextureRect.new()
	arrows.texture = DOCK[App.SWAP]["icon"]
	arrows.modulate = GREEN
	arrows.custom_minimum_size = Vector2(30, 30)
	arrows.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrows.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrows)
	row.move_child(arrows, 1)
	_swap_button = _term_button("Swap")
	_swap_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_swap_button.custom_minimum_size.y = 60
	_swap_button.pressed.connect(func() -> void:
		Game.swap_subjects(_picked[0], _picked[1])
		Sfx.play("hack_send"))
	page.add_child(_swap_button)
	return page


func _candidates(which: App) -> Array[int]:
	if not Game.has_phone_powers():
		return []
	if which == App.SWAP:
		return Game.swappable_ids()
	var ids: Array[int] = []
	ids.assign(Game.unbuzzed().filter(func(id: int) -> bool: return id != Net.local_id()))
	return ids


func _is_used(which: App) -> bool:
	return (Game.POWER_BUZZ if which == App.BUZZ else Game.POWER_SWAP) in Game.powers_used


func _refresh_pickers() -> void:
	for which: App in _pickers:
		var picker: Dictionary = _pickers[which]
		var ids := _candidates(which)
		var used := _is_used(which)
		if which == App.SWAP:
			_picked.assign([] if used else _picked.filter(func(id: int) -> bool: return id in ids))
		var buttons := (picker["list"] as Control).get_children()
		for i in buttons.size():
			var button := buttons[i] as Button
			button.visible = i < ids.size()
			if i < ids.size():
				button.set_meta(&"player", ids[i])
				_show_player(button, ids[i])
				button.set_pressed_no_signal(which == App.SWAP and ids[i] in _picked)
				button.disabled = used or ids.size() < int(picker["count"])
		(picker["status"] as Label).text = tr("Used. Back next round.") if used \
			else tr("Not enough players left") if ids.size() < int(picker["count"]) \
			else "%s\n%s" % [tr(picker["hint"]), tr("Once per round")]
		# Dans le dock : icone grise et cochee.
		_used_marks[which].visible = used
		for state: StringName in DOCK_STATES:
			(_dock_buttons[which].get_theme_stylebox(state) as StyleBoxFlat).bg_color = USED_COLOR if used else DOCK[which]["color"]
	for i in _swap_slots.size():
		_swap_slots[i].disabled = i >= _picked.size()
		if i < _picked.size():
			_show_player(_swap_slots[i], _picked[i])
		else:
			_swap_slots[i].text = "?"
	_swap_button.disabled = _picked.size() < 2


## Choisit ou oublie un joueur. Un de trop : le premier choisi s'en va.
func _pick(player_id: int) -> void:
	if player_id in _picked:
		_picked.erase(player_id)
	else:
		_picked.append(player_id)
		if _picked.size() > 2:
			_picked.pop_front()
	_refresh_pickers()


func _player_button() -> Button:
	var button := _term_button("")
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _show_player(button: Button, player_id: int) -> void:
	button.text = tr("You") if player_id == Net.local_id() else Net.player_name(player_id)
	button.add_theme_color_override("font_color", Net.player_color(player_id))


# --- Habillage ---------------------------------------------------------------------

func _page(title: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_theme_constant_override("separation", 12)
	_page_holder.add_child(page)
	var label := _term_label(title)
	label.theme_type_variation = &"TermTitle"
	label.add_theme_font_size_override("font_size", 28)
	page.add_child(label)
	return page


func _term_label(text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"TermLabel"
	label.add_theme_font_size_override("font_size", 21)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	return label


func _term_button(text: String) -> Button:
	var button := Button.new()
	button.theme_type_variation = &"TermButton"
	button.mouse_filter = Control.MOUSE_FILTER_PASS  # le clic droit va a StagePhase (ranger le telephone)
	button.focus_mode = Control.FOCUS_NONE  # Espace fait sauter, il ne clique pas
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.text = text
	return button


func _build_dock() -> void:
	var dock := HBoxContainer.new()
	dock.alignment = BoxContainer.ALIGNMENT_CENTER
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_theme_constant_override("separation", 4)
	add_child(dock)
	var group := ButtonGroup.new()
	for i in DOCK.size():
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 84
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 4)
		dock.add_child(column)
		var button := Button.new()
		button.toggle_mode = true
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(66, 66)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.icon = DOCK[i]["icon"]
		button.expand_icon = true
		for color: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color"]:
			button.add_theme_color_override(color, Color.WHITE)
		for state in DOCK_STATES:
			var style := StyleBoxFlat.new()
			style.bg_color = DOCK[i]["color"]
			style.set_corner_radius_all(16)
			style.set_content_margin_all(18)
			# L'appli ouverte est cerclee de blanc, comme celle qu'on survole, en plus marque.
			style.border_color = Color(1, 1, 1, 0.35 if state == &"hover" else 1.0)
			style.set_border_width_all(0 if state == &"normal" else 4)
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(open.bind(i))
		column.add_child(button)
		_dock_buttons.append(button)
		# Sa touche dans un coin, et une coche dans l'autre une fois utilisee.
		var key := _dock_label(str(i + 1))
		key.position = Vector2(7, 1)
		button.add_child(key)
		var mark := TextureRect.new()
		mark.texture = USED_ICON
		mark.modulate = GREEN
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.size = Vector2(22, 22)
		mark.position = Vector2(40, 4)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.hide()
		button.add_child(mark)
		_used_marks.append(mark)
		var label := _dock_label(DOCK[i]["name"])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		column.add_child(label)
	_dock_ring = Control.new()
	_dock_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dock_ring.draw.connect(func() -> void:
		var center := _dock_ring.size / 2.0
		_dock_ring.draw_arc(center, 21.0, 0.0, TAU, 48, Color(0, 0, 0, 0.35), 4.0, true)
		if Game.bleep_charge > 0.0:
			_dock_ring.draw_arc(center, 21.0, -PI / 2.0, -PI / 2.0 + TAU * Game.bleep_charge, 48, Color.WHITE, 4.0, true))
	_dock_buttons[App.BLEEP].add_child(_dock_ring)


func _dock_label(text: String) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", get_theme_font(&"font", &"TermLabel"))
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97))
	label.text = text
	return label
