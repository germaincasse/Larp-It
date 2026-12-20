class_name Phone
extends Control
## Telephone du joueur pendant les exposes : il le sort pour relire ses notes.
## Range, seul le haut depasse en bas de l'ecran. La scene qui l'utilise appelle
## toggle() et set_sideways() ; le telephone ne lit aucune touche lui-meme.
## Tout le monde peut le tourner (set_sideways) : les autres voient un telephone a l'horizontale
## (Avatar.set_phone_sideways), pour bluffer. Tourne, il montre les notes en grand, sauf au larpeur
## qui a encore de la batterie : son ordinateur (Desktop), pour chercher son sujet.
## Celui du larpeur a en plus ses applis (PhoneApps) : la souris y passe tant qu'il est sorti
## (StagePhase._phoning).

signal raised_changed(raised: bool)
## Le telephone sorti vient d'etre tourne ou remis droit.
signal sideways_changed(sideways: bool)
## (larpeur) Bouton "Close" du telephone tourne : il veut le ranger (et pouvoir marcher).
signal exit_requested

## Le telephone tourne : le droit couche sur le cote, ses mesures (coque, coins, camera) agrandies
## d'autant pour que le bureau du larpeur reste lisible.
const LANDSCAPE_SCALE := 2.25
## Ecart entre la camera, sur le cote, et le contenu de l'ecran tourne.
const CAMERA_GAP := 24.0
## Bureau du larpeur, concu en 1920x1080 : reduit pour tenir dans l'ecran tourne.
const DESKTOP_SIZE := Vector2(1920, 1080)
## Lettres par rangee d'une colonne des notes tournees, a peu pres : pour les couper a mi-hauteur.
const NOTES_ROW_CHARS := 46
const CLOSE_ICON := preload("res://assets/icons/lucide/x.svg")

## Descente du telephone quand il est range, en pixels (0 = entierement sorti).
@export var lowered_offset: float = 778.0
## Duree du mouvement, en secondes.
@export var move_time: float = 0.28
## Pixels de defilement des notes par cran de molette.
@export var scroll_step: int = 90

var raised := false
## Defi de la roue (Sponsor Break, Plot Twist...), deja traduit, affiche au-dessus des
## notes ("" : aucun).
var prompt := ""
## Telephone sorti et tourne a l'horizontale.
var sideways := false

var _tween: Tween
var _apps: PhoneApps  ## (larpeur) null tant que le joueur local ne l'a pas ete
var _landscape: Panel  ## le telephone tourne, fait a la premiere fois
var _land_clock: Label
var _notes_page: Control  ## ses notes en grand, sur deux colonnes
var _land_scroll: ScrollContainer
var _land_columns: Array[Label] = []
var _pages: Control  ## sous la barre d'etat : les notes, ou le PC
var _desktop: Desktop  ## (larpeur) son PC, fait la premiere fois qu'il en a besoin
var _pc := false  ## tourne, il montre le PC du larpeur (sinon les notes)
var _battery: Label  ## (larpeur) secondes de PC restantes, a cote de la batterie
var _close: Button

@onready var _body: Control = %Body
@onready var _notes: Label = %PhoneNotes
@onready var _scroll: ScrollContainer = %PhoneScroll
@onready var _clock: Label = %PhoneClock
## Rappel des touches (sortir, tourner) pose juste au-dessus du telephone range :
## il suit le telephone, et laisse la barre des touches du bas plus courte (elle passait
## sous le haut du telephone chez l'orateur).
@onready var _hint: Control = %Hint
@onready var _notes_header: Control = $Body/Screen/VBox/Header
## Rappel de la touche pour tourner le telephone, copie de celui de la touche pour le sortir.
var _turn_key: Label
var _turn_action: Label


func _ready() -> void:
	_body.offset_transform_position = Vector2(0.0, lowered_offset)
	var hint_row := $Body/Hint/HBox as HBoxContainer
	var key_chip := ($Body/Hint/HBox/Key as Control).duplicate() as Control
	_turn_action = ($Body/Hint/HBox/Action as Label).duplicate() as Label
	hint_row.add_child(key_chip)
	hint_row.add_child(_turn_action)
	key_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_turn_key = key_chip.get_node(^"Label") as Label
	_turn_action.text = "Turn phone"
	($Body/Hint/HBox/Action as Label).text = "Phone"  # pareil pour tous : rien a lire chez le larpeur
	_refresh_key()
	Profile.bindings_changed.connect(_refresh_key)
	refresh()


func _refresh_key() -> void:
	($Body/Hint/HBox/Key/Label as Label).text = TalkHud.key_label(&"talk_phone")
	_turn_key.text = TalkHud.key_label(&"talk_phone_turn")


## Relit les notes du joueur et met l'horloge a l'heure.
func refresh() -> void:
	# Closed Book (roue des evenements), ou l'hote a decoche les notes sur le telephone
	# (rules.phone_notes) : l'heure et les defis de la roue restent.
	if TalkEvents.active(TalkEvents.CLOSED_BOOK) or not Game.shows_phone_notes():
		_notes.text = tr("Notes are hidden")
	else:
		var notes := TalkEvents.notes_text(Game.clean_text(Game.notes), Game.round_index * 31 + Game.talk_index)
		_notes.text = notes if not notes.strip_edges().is_empty() else tr("(no notes)")
	if not prompt.is_empty():
		_notes.text = "%s\n\n%s" % [prompt, _notes.text]
	var now := Time.get_time_dict_from_system()
	_clock.text = "%d:%02d" % [int(now["hour"]), int(now["minute"])]
	if _landscape != null:
		_land_clock.text = _clock.text
		_fill_columns(_notes.text)
	_refresh_apps()


## Vrai quand le telephone a des applis ou cliquer (larpeur, pendant un expose).
func has_apps() -> bool:
	return Game.has_phone_powers()


## Revient aux notes (un defi de la roue vient d'arriver).
func show_notes() -> void:
	if _apps != null:
		_apps.open(PhoneApps.App.NOTES)


## Touche 1 a 3, telephone sorti et droit : change d'appli. Faux si elle n'est pas pour lui.
## Tourne, les touches ne changent rien (elles ne choisissent pas non plus d'objet a lancer).
func press_key(slot: int) -> bool:
	if not has_apps() or slot < 0 or slot >= PhoneApps.shown_apps().size():
		return false
	if not sideways:
		_apps.press_key(slot)
	return true


## Le point le plus proche de `at` sur l'ecran du telephone sorti : la souris y reste.
func clamp_cursor(at: Vector2) -> Vector2:
	var area := screen_rect().grow(-18.0)
	return at.clamp(area.position, area.end)


## Le telephone a l'ecran : tourne ou droit. Tourne, sa place finale : il pivote et grandit
## encore un instant (set_sideways), sa position ne bouge pas.
func screen_rect() -> Rect2:
	return Rect2(_landscape.position, _landscape.size) if sideways else get_global_rect()


func _process(delta: float) -> void:
	if not (sideways and _pc):
		return
	Game.phone_battery = maxf(Game.phone_battery - delta / maxf(Game.rules.larper_phone_time, 0.01), 0.0)
	_battery.text = "%d s" % ceili(Game.phone_battery * Game.rules.larper_phone_time)
	if not Game.can_research_on_phone():
		Sfx.play("window_close", -10.0)
		set_sideways(false)  # batterie vide, ou c'est son tour : le telephone se remet droit


func _refresh_apps() -> void:
	if has_apps() and _apps == null:
		_apps = PhoneApps.new()
		var column := $Body/Screen/VBox
		column.add_child(_apps)
		column.move_child(_apps, $Body/Screen/VBox/HomeBar.get_index())
		_apps.app_changed.connect(_refresh_apps)
		_apps.turn_requested.connect(set_sideways.bind(true))
	if _apps != null:
		_apps.visible = has_apps()
	var notes_shown := not has_apps() or _apps.app == PhoneApps.App.NOTES
	_notes_header.visible = notes_shown
	_scroll.visible = notes_shown
	if _close != null:
		_close.visible = has_apps()  # les autres n'ont pas la souris dans le telephone


## Tourne le telephone sorti (`on`) ou le remet droit. Le larpeur qui a encore de la batterie y
## voit son PC ; les autres, et lui sans batterie, leurs notes en grand.
func set_sideways(on: bool) -> void:
	on = on and raised
	if on == sideways:
		return
	sideways = on
	if on and _landscape == null:
		_build_landscape()
	_body.visible = not on
	_landscape.visible = on
	if on:
		_pc = Game.can_research_on_phone()
		if _pc and _desktop == null:
			_build_desktop()
		if _desktop != null:
			_desktop.visible = _pc
		_notes_page.visible = not _pc
		_land_scroll.scroll_vertical = 0
		_battery.visible = _pc
		refresh()
		# Le telephone part droit (camera en haut) et pivote d'un quart de tour vers la gauche en
		# grandissant jusqu'au milieu de l'ecran.
		Sfx.play("window_open", -10.0)
		_landscape.position = (get_viewport_rect().size - _landscape.size) / 2.0
		_landscape.rotation = PI / 2.0
		_landscape.scale = Vector2.ONE * 0.4
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_landscape, "rotation", 0.0, move_time * 1.4)
		tween.tween_property(_landscape, "scale", Vector2.ONE, move_time * 1.4)
	sideways_changed.emit(on)


## Le telephone tourne : le droit couche sur le cote (memes proportions, coins et camera, agrandis),
## fait des memes pieces dupliquees : sa barre d'etat (heure, reseau, batterie ; en plus pour le
## larpeur le bouton pour sortir et les secondes de son PC), puis ses notes en grand sur deux
## colonnes, ou son PC, et la barre du bas.
func _build_landscape() -> void:
	_landscape = Panel.new()
	_landscape.top_level = true  # au milieu de l'ecran, pas dans le coin du telephone droit
	_landscape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_landscape.add_theme_stylebox_override(&"panel", _scaled_style(_body, LANDSCAPE_SCALE))
	_landscape.size = Vector2(size.y, size.x) * LANDSCAPE_SCALE
	_landscape.pivot_offset = _landscape.size / 2.0
	add_child(_landscape)
	var upright := $Body/Screen as Control
	var screen := PanelContainer.new()
	screen.clip_contents = true
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_theme_stylebox_override(&"panel", _scaled_style(upright, LANDSCAPE_SCALE))
	screen.position = Vector2.ONE * upright.offset_left * LANDSCAPE_SCALE
	screen.size = _landscape.size - screen.position * 2.0
	_landscape.add_child(screen)
	# La camera du haut du telephone droit, maintenant au milieu du cote gauche (il tourne vers la
	# gauche, voir set_sideways). Le contenu de l'ecran s'en ecarte des deux cotes, comme une appli
	# de telephone a l'horizontale.
	var camera_up := $Body/Island as Control
	var camera := camera_up.duplicate() as Control
	camera.add_theme_stylebox_override(&"panel", _scaled_style(camera_up, LANDSCAPE_SCALE))
	_landscape.add_child(camera)
	camera.set_anchors_preset(Control.PRESET_TOP_LEFT)
	camera.size = Vector2(camera_up.offset_bottom - camera_up.offset_top, camera_up.offset_right - camera_up.offset_left) * LANDSCAPE_SCALE
	camera.position = Vector2(camera_up.offset_top * LANDSCAPE_SCALE, (_landscape.size.y - camera.size.y) / 2.0)
	var side := roundi(camera.position.x + camera.size.x + CAMERA_GAP - screen.position.x)
	var column := ($Body/Screen/VBox as Control).duplicate(0) as VBoxContainer
	for child in column.get_children():
		child.free()  # seulement la colonne : ses pieces sont reprises une a une
	screen.add_child(column)
	var status := ($Body/Screen/VBox/StatusBar as Control).duplicate() as Control
	status.add_theme_constant_override(&"margin_left", side)
	status.add_theme_constant_override(&"margin_right", side)
	column.add_child(status)
	var bar := status.get_node(^"HBox") as HBoxContainer
	_land_clock = bar.get_node(^"PhoneClock") as Label
	_land_clock.unique_name_in_owner = false
	_close = Button.new()
	_close.text = "Close"
	_close.icon = CLOSE_ICON
	_close.focus_mode = Control.FOCUS_NONE
	_close.add_theme_font_override("font", _clock.get_theme_font(&"font"))
	_close.add_theme_font_size_override("font_size", 18)
	_close.add_theme_constant_override("icon_max_width", 18)
	for color: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"icon_normal_color", &"icon_hover_color", &"icon_pressed_color"]:
		_close.add_theme_color_override(color, Color.WHITE)
	for state: StringName in [&"normal", &"hover", &"pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#c0392b").lightened(0.15 if state == &"hover" else 0.0).darkened(0.15 if state == &"pressed" else 0.0)
		style.set_corner_radius_all(14)
		style.content_margin_left = 12.0
		style.content_margin_right = 14.0
		_close.add_theme_stylebox_override(state, style)
	_close.pressed.connect(exit_requested.emit)
	_close.visible = has_apps()
	bar.add_child(_close)
	bar.move_child(_close, 0)
	_battery = _land_clock.duplicate() as Label
	_battery.size_flags_horizontal = Control.SIZE_FILL
	_battery.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	bar.add_child(_battery)
	_pages = Control.new()
	_pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pages.clip_contents = true
	_pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pages.resized.connect(_fit_desktop)
	column.add_child(_pages)
	# Les notes : le titre du telephone droit, puis deux colonnes qui defilent ensemble.
	_notes_page = VBoxContainer.new()
	_notes_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes_page.add_theme_constant_override("separation", 10)
	_pages.add_child(_notes_page)
	_notes_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var header_margin := _notes_header.get_theme_constant(&"margin_left")
	_notes_page.offset_left = side - header_margin  # le titre sous l'heure
	_notes_page.offset_right = header_margin - side
	# Copies du telephone droit, visibles meme si lui montre Swap (il cache alors ses notes).
	var header := _notes_header.duplicate() as Control
	header.visible = true
	_notes_page.add_child(header)
	_land_scroll = _scroll.duplicate(0) as ScrollContainer
	_land_scroll.visible = true
	for child in _land_scroll.get_children():
		child.free()
	_land_scroll.unique_name_in_owner = false
	_notes_page.add_child(_land_scroll)
	var margin := ($Body/Screen/VBox/PhoneScroll/Margin as Control).duplicate(0) as MarginContainer
	for child in margin.get_children():
		child.free()
	_land_scroll.add_child(margin)
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 56)
	margin.add_child(columns)
	for i in 2:
		var label := _notes.duplicate() as Label
		label.unique_name_in_owner = false
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # en haut, meme la plus courte
		label.add_theme_font_size_override("font_size", 28)
		columns.add_child(label)
		_land_columns.append(label)
	var home_bar := ($Body/Screen/VBox/HomeBar as Control).duplicate() as Control
	home_bar.custom_minimum_size.x *= LANDSCAPE_SCALE
	column.add_child(home_bar)


## Le style (coque, ecran ou camera) de `control`, aux coins arrondis `factor` fois plus grands.
func _scaled_style(control: Control, factor: float) -> StyleBoxFlat:
	var style := control.get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
	style.set_corner_radius_all(roundi(style.corner_radius_top_left * factor))
	return style


## Coupe les notes en deux colonnes, a peu pres a mi-hauteur : chaque ligne compte les rangees
## qu'elle prendra une fois coupee a la largeur d'une colonne. Une ligne vide tout pres du milieu
## (entre deux paragraphes) passe avant : un titre reste avec ses lignes.
func _fill_columns(text: String) -> void:
	var lines := text.split("\n")
	var rows: Array[int] = []
	var total := 0
	for line in lines:
		rows.append(maxi(1, ceili(line.length() / float(NOTES_ROW_CHARS))))
		total += rows[-1]
	var cut := lines.size()
	var above := 0
	for i in rows.size():
		if above * 2 >= total:
			cut = i
			break
		above += rows[i]
	for shift: int in [0, -1, 1, -2, 2, -3, 3]:
		var at := cut + shift
		if at > 0 and at < lines.size() and lines[at - 1].strip_edges().is_empty():
			cut = at
			break
	_land_columns[0].text = "\n".join(lines.slice(0, cut)).strip_edges(false, true)
	_land_columns[1].text = "\n".join(lines.slice(cut))


## (larpeur) Son ordinateur sur l'ecran du telephone tourne (Desktop, sans console de hack).
func _build_desktop() -> void:
	_desktop = (load("res://scenes/desktop/desktop.tscn") as PackedScene).instantiate() as Desktop
	_pages.add_child(_desktop)
	_desktop.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_desktop.size = DESKTOP_SIZE
	_fit_desktop()
	_desktop.start_phone_session()


## (larpeur) Son bureau, en 16/9, aussi grand que l'ecran tourne le permet, au milieu.
func _fit_desktop() -> void:
	if _desktop == null or _pages.size.y <= 0.0:
		return  # ecran pas encore place : _pages.resized rappelle
	var fit := minf(_pages.size.x / DESKTOP_SIZE.x, _pages.size.y / DESKTOP_SIZE.y)
	_desktop.scale = Vector2.ONE * fit
	_desktop.position = (_pages.size - DESKTOP_SIZE * fit) / 2.0


func toggle() -> void:
	set_raised(not raised)


## Sort ou range le telephone. `animate` a false le place tout de suite. Range, il se remet droit.
func set_raised(value: bool, animate: bool = true) -> void:
	if value == raised:
		return
	raised = value
	# Sorti, le telephone se suffit : le rappel ne flotterait plus qu'en haut de l'ecran.
	_hint.visible = not raised
	if raised:
		refresh()
		_scroll.scroll_vertical = 0
	else:
		set_sideways(false)
		_refresh_apps()
	if _tween != null:
		_tween.kill()
	var target := Vector2(0.0, 0.0 if raised else lowered_offset)
	if animate and is_inside_tree():
		Sfx.play("window_open" if raised else "window_close", -10.0)
		_tween = create_tween().set_trans(Tween.TRANS_BACK if raised else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_body, "offset_transform_position", target, move_time)
	else:
		_body.offset_transform_position = target
	raised_changed.emit(raised)


## Fait defiler les notes : `steps` positif vers le bas, negatif vers le haut.
func scroll_notes(steps: int) -> void:
	var scroll := _land_scroll if sideways and not _pc else _scroll
	scroll.scroll_vertical += steps * scroll_step
