class_name PhoneApps
extends VBoxContainer
## (larpeur) Applis de son telephone pendant les exposes, habillees comme la console de hack
## (HackConsole) : Swap (cache pour l'instant, Game.rules.subject_swap) echange les sujets de deux joueurs
## qui n'ont pas encore parle (pour rendre un autre suspect), PC (diffuse sur le telephone) le tourne (Phone.set_sideways) pour chercher son sujet sur son
## ordinateur, tant qu'il reste de la batterie (Game.phone_battery). Le dock du bas change d'appli,
## a la souris ou avec les touches 1 a 3 (press_key), et montre ce qui reste a utiliser ; dans Notes,
## c'est Phone qui affiche les notes a la place de la page.
## Cree par Phone, seulement chez le larpeur.

signal app_changed
## Bouton ou touche du PC : Phone tourne le telephone (le PC n'est pas une page du telephone droit).
signal turn_requested

## Dans l'ordre du dock et des touches 1 a 3.
enum App { SWAP, PC, NOTES }

## Nom, icone et couleur de chaque appli dans le dock.
const DOCK: Array[Dictionary] = [
	{"name": "Swap", "icon": preload("res://assets/icons/lucide/arrow-right-left.svg"), "color": Color("#16775c")},
	{"name": "PC", "icon": preload("res://assets/icons/lucide/laptop.svg"), "color": Color("#2c6fd1")},
	{"name": "Notes", "icon": preload("res://assets/icons/lucide/sticky-note.svg"), "color": Color("#f59a0b")},
]
const USED_ICON := preload("res://assets/icons/lucide/circle-check.svg")
## Fond de l'icone d'une appli deja utilisee pendant la manche (ou du PC sans batterie).
const USED_COLOR := Color("#3a3f47")
const DOCK_STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed"]
## Vert de la console de hack.
const GREEN := Color(0.3, 1.0, 0.55)

var app := App.NOTES

var _pages: Array[Control] = []  ## une par App ; null pour PC et Notes
var _page_holder: PanelContainer
var _dock_buttons: Array[Button] = []
var _used_marks: Array[TextureRect] = []  ## coche de chaque icone du dock
var _dock_ring: Control  ## batterie autour de l'icone du PC
var _ring_charge := -1.0  ## derniere charge dessinee dans cette jauge
var _pc_usable := true  ## dernier etat du PC montre dans le dock
var _status: Label  ## mode d'emploi de Swap, ou pourquoi il est bloque
var _list: GridContainer  ## boutons des joueurs
var _picked: Array[int] = []  ## joueurs choisis, un par case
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
	_pages = [_build_swap(), null, null]
	_build_dock()
	Game.hack_cooldowns_changed.connect(_refresh_swap)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh_swap())
	Net.players_changed.connect(_refresh_swap)
	_refresh_swap()
	open(app)


func open(new_app: App) -> void:
	if new_app == App.PC:
		if Game.can_research_on_phone():  # sinon batterie vide, ou son tour est passe
			turn_requested.emit()
		return
	app = new_app
	for i in _pages.size():
		if _pages[i] != null:
			_pages[i].visible = i == app
		_dock_buttons[i].set_pressed_no_signal(i == app)
	_page_holder.visible = _pages[app] != null
	size_flags_vertical = Control.SIZE_EXPAND_FILL if _pages[app] != null else Control.SIZE_SHRINK_END
	app_changed.emit()


## Applis du dock, dans l'ordre des touches : Swap est retire pour l'instant (Game.rules.subject_swap).
static func shown_apps() -> Array[App]:
	var apps: Array[App] = [App.PC, App.NOTES]
	if Game.rules.subject_swap:
		apps.push_front(App.SWAP)
	return apps


## Touche 1, 2... (`slot` a partir de 0) : ouvre l'appli de cette place dans le dock.
func press_key(slot: int) -> void:
	var apps := shown_apps()
	if slot >= 0 and slot < apps.size():
		open(apps[slot])


func _process(_delta: float) -> void:
	var usable := Game.can_research_on_phone()
	if usable != _pc_usable:
		_pc_usable = usable
		_dock_buttons[App.PC].disabled = not usable  # gris (style "disabled" du dock)
	if _ring_charge != Game.phone_battery:
		_ring_charge = Game.phone_battery
		_dock_ring.queue_redraw()


# --- Swap : choisir deux joueurs -----------------------------------------------------

## Deux cases "Bob <-> Alice" : un clic sur un joueur remplit la suivante, un clic sur une case la vide.
func _build_swap() -> Control:
	var page := _page("Swap subjects")
	_status = _term_label("")
	page.add_child(_status)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(row)
	for i in 2:
		var slot := _player_button()
		slot.alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.custom_minimum_size.y = 60
		slot.pressed.connect(func() -> void:
			_picked.remove_at(i)
			_refresh_swap())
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
	# Deux colonnes de joueurs : les cases et le bouton prennent la place de trois joueurs.
	_list = GridContainer.new()
	_list.columns = 2
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_list)
	for i in Net.MAX_PLAYERS:
		var button := _player_button()
		button.toggle_mode = true
		button.pressed.connect(func() -> void: _pick(int(button.get_meta(&"player"))))
		_list.add_child(button)
	_swap_button = _term_button("Swap")
	_swap_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_swap_button.custom_minimum_size.y = 60
	_swap_button.pressed.connect(func() -> void:
		Game.swap_subjects(_picked[0], _picked[1])
		Sfx.play("hack_send"))
	page.add_child(_swap_button)
	return page


func _refresh_swap() -> void:
	var ids: Array[int] = []
	if Game.has_phone_powers():
		ids = Game.swappable_ids()
	var used := Game.POWER_SWAP in Game.powers_used
	_picked.assign([] if used else _picked.filter(func(id: int) -> bool: return id in ids))
	var buttons := _list.get_children()
	for i in buttons.size():
		var button := buttons[i] as Button
		button.visible = i < ids.size()
		if i < ids.size():
			button.set_meta(&"player", ids[i])
			_show_player(button, ids[i])
			button.set_pressed_no_signal(ids[i] in _picked)
			button.disabled = used or ids.size() < 2
	_status.text = tr("Used. Back next round.") if used \
		else tr("Not enough players left") if ids.size() < 2 \
		else "%s\n%s" % [tr("Swap the subjects of two players. They keep their notes."), tr("Once per round")]
	# Dans le dock : icone grise et cochee.
	_used_marks[App.SWAP].visible = used
	for state: StringName in DOCK_STATES:
		(_dock_buttons[App.SWAP].get_theme_stylebox(state) as StyleBoxFlat).bg_color = USED_COLOR if used else DOCK[App.SWAP]["color"]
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
	_refresh_swap()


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
		button.toggle_mode = i != App.PC  # le PC tourne le telephone, il ne reste pas enfonce
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.button_group = group if button.toggle_mode else null
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(66, 66)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.icon = DOCK[i]["icon"]
		button.expand_icon = true
		for color: StringName in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color", &"icon_disabled_color"]:
			button.add_theme_color_override(color, Color.WHITE)
		for state in DOCK_STATES + [&"disabled"]:
			var style := StyleBoxFlat.new()
			style.bg_color = USED_COLOR if state == &"disabled" else DOCK[i]["color"]
			style.set_corner_radius_all(16)
			style.set_content_margin_all(18)
			# L'appli ouverte est cerclee de blanc, comme celle qu'on survole, en plus marque.
			style.border_color = Color(1, 1, 1, 0.35 if state == &"hover" else 1.0)
			style.set_border_width_all(0 if state in [&"normal", &"disabled"] else 4)
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(open.bind(i))
		column.add_child(button)
		_dock_buttons.append(button)
		# Sa touche dans un coin, et une coche dans l'autre une fois utilisee.
		column.visible = i in shown_apps()
		var key := _dock_label(str(shown_apps().find(i) + 1))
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
		if Game.phone_battery > 0.0:
			_dock_ring.draw_arc(center, 21.0, -PI / 2.0, -PI / 2.0 + TAU * Game.phone_battery, 48, Color.WHITE, 4.0, true))
	_dock_buttons[App.PC].add_child(_dock_ring)


func _dock_label(text: String) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", get_theme_font(&"font", &"TermLabel"))
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.94, 0.95, 0.97))
	label.text = text
	return label
