class_name Office
## Kit "Office OS" : maquettes B-* et BC-* de l'artefact "Larp It UI design proposals".
## Couleurs, theme construit en code et petites briques (textes, boites, boutons, pastilles).
## Les maquettes font 1280x720, le jeu 1920x1080 : toutes leurs tailles sont multipliees par 1.5.

## Couleurs neutres, [claire, sombre] (reglage "Dark mode", voir l'autoload DarkMode). WHITE est le
## fond des cartes et des boutons ; un texte pose sur une couleur vive ou sur STRIP prend ON_COLOR.
const PALETTE := {
	"INK": ["1B1E24", "E8EAEE"],
	"MUTED": ["4D5562", "A9B1BD"],
	"GREY": ["6B7280", "8F98A5"],
	"SUBTLE": ["9AA3B0", "6D7683"],
	"BORDER": ["BFC4CC", "4A5160"],
	"RULE": ["D5D8DE", "3D4350"],
	"RULE_LIGHT": ["E6E8EC", "353A46"],
	"PANEL": ["F5F6F8", "1D2027"],
	"WHITE": ["FFFFFF", "262A33"],
	"STRIP": ["1B1E24", "0E1014"],
	"GREEN_TEXT": ["0E7A36", "4ADE80"],
	"GREEN_SOFT": ["E9F9EF", "17382A"],
	"RED_TEXT": ["C21F2C", "FF7B84"],
	"RED_SOFT": ["FDECEE", "43242B"],
	"RED_LINE": ["F3B4BA", "7A3A43"],
	"AMBER_TEXT": ["8A5A00", "F5BE5B"],
	"AMBER_SOFT": ["FFF4E0", "3B2F19"],
	"AMBER_LINE": ["F2C77A", "7A5D28"],
	"SWITCH_OFF": ["C9CDD4", "4D5360"],
}
static var INK := Color(PALETTE["INK"][0])
static var MUTED := Color(PALETTE["MUTED"][0])
static var GREY := Color(PALETTE["GREY"][0])
static var SUBTLE := Color(PALETTE["SUBTLE"][0])
static var BORDER := Color(PALETTE["BORDER"][0])
static var RULE := Color(PALETTE["RULE"][0])
static var RULE_LIGHT := Color(PALETTE["RULE_LIGHT"][0])
static var PANEL := Color(PALETTE["PANEL"][0])
static var WHITE := Color(PALETTE["WHITE"][0])
static var STRIP := Color(PALETTE["STRIP"][0])  # bandeaux et pastilles sombres, dans les deux modes
static var GREEN_TEXT := Color(PALETTE["GREEN_TEXT"][0])
static var GREEN_SOFT := Color(PALETTE["GREEN_SOFT"][0])
static var RED_TEXT := Color(PALETTE["RED_TEXT"][0])
static var RED_SOFT := Color(PALETTE["RED_SOFT"][0])
static var RED_LINE := Color(PALETTE["RED_LINE"][0])
static var AMBER_TEXT := Color(PALETTE["AMBER_TEXT"][0])
static var AMBER_SOFT := Color(PALETTE["AMBER_SOFT"][0])
static var AMBER_LINE := Color(PALETTE["AMBER_LINE"][0])
static var SWITCH_OFF := Color(PALETTE["SWITCH_OFF"][0])

const ON_COLOR := Color.WHITE
const GREEN := Color("1FCB5A")
const GREEN_INK := Color("06200F")
const RED := Color("E5333F")
const AMBER := Color("F2A31B")
const BLUE := Color("3D7BFF")
const SLATE := Color("5B6472")
const PINK := Color("EC4899")
const TWITCH := Color("9146FF")

const _INTER := preload("res://assets/fonts/Inter-Variable.ttf")
const _WGHT := 2003265652  ## etiquette OpenType "wght"

static var _theme: Theme
static var _fonts := {}


## Passe la palette en sombre ou en clair. Les noeuds deja faits sont repeints par DarkMode.
static func set_dark(on: bool) -> void:
	var kit: GDScript = load("res://scripts/office/office.gd")
	for key: String in PALETTE:
		kit.set(key, Color(PALETTE[key][int(on)]))
	if _theme != null:
		_neutral_icons(_theme)


## Couleur lisible en texte sur les panneaux : assombrie en clair, eclaircie en sombre.
static func readable(color: Color) -> Color:
	if INK.get_luminance() > 0.5:
		while color.get_luminance() < 0.35:
			color = color.lightened(0.1)
	else:
		while color.get_luminance() > 0.42:
			color = color.darkened(0.1)
	return color


## Inter a la graisse voulue ; `tabular` aligne les chiffres (horloges, compteurs).
static func font(weight := 400, tabular := false) -> FontVariation:
	var key := "%d%s" % [weight, tabular]
	if not _fonts.has(key):
		var variation := FontVariation.new()
		variation.base_font = _INTER
		variation.variation_opentype = {_WGHT: weight}
		if tabular:
			variation.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_fonts[key] = variation
	return _fonts[key]


## Icone SVG rasterisee a la volee (interrupteurs, curseurs, fleches) : nette a toute taille.
static func svg(source: String) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string(source)
	return ImageTexture.create_from_image(image)


## Carre arrondi colore en texture (icone d'un bouton : penser a Office.keep_icon_colors).
## `glyph` : picto blanc (lucide) pose au centre, comme app_icon.
static func square_icon(color: Color, side := 27, glyph: Texture2D = null) -> ImageTexture:
	var square := svg("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'><rect width='%d' height='%d' rx='%d' fill='#%s'/></svg>" % [
		side, side, side, side, int(side * 0.28), color.to_html(false)])
	if glyph == null:
		return square
	var image := square.get_image()
	var mark := glyph.get_image()
	if mark.is_compressed():
		mark.decompress()
	mark.convert(image.get_format())
	var inner := roundi(side * 0.6)
	mark.resize(inner, inner, Image.INTERPOLATE_LANCZOS)
	var at := (side - inner) / 2
	image.blend_rect(mark, Rect2i(0, 0, inner, inner), Vector2i(at, at))
	return ImageTexture.create_from_image(image)


## Le theme teinte les icones des boutons ; une icone deja coloree garde ses couleurs.
static func keep_icon_colors(button: Button) -> void:
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(state, Color.WHITE)


## Boite arrondie. `pad` : marges interieures [horizontale, verticale].
static func box(bg: Color, radius := 0, line := Color.TRANSPARENT, line_width := 0, pad := Vector2.ZERO) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.corner_detail = 8
	style.border_color = line
	style.set_border_width_all(line_width)
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	style.anti_aliasing = true
	return style


## Boite de fenetre ou de bandeau flottant : fond clair, liseré, sans ombre portee.
static func floating(bg := PANEL, radius := 18) -> StyleBoxFlat:
	var style := box(bg, radius, BORDER, 2)
	return style


static func label(text: String, size := 21, weight := 400, color := INK) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", font(weight))
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node


## Couleur d'un texte mis a jour a chaque image : reposer la meme couleur referait toute la mise
## en forme du texte (Godot ne compare pas), donc on ne la pose que si elle change.
static func tint(node: Label, color: Color) -> void:
	if not node.has_theme_color_override("font_color") or node.get_theme_color("font_color") != color:
		node.add_theme_color_override("font_color", color)


## Petite legende en capitales espacees (MODE, ROUNDS, TIME LEFT...).
static func caption(text: String, color := MUTED, size := 15) -> Label:
	var node := label(text, size, 600, color)
	node.uppercase = true
	return node


static func hbox(separation := 0) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func vbox(separation := 0) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func margin(left: int, top: int, right := -1, bottom := -1) -> MarginContainer:
	var node := MarginContainer.new()
	node.add_theme_constant_override("margin_left", left)
	node.add_theme_constant_override("margin_top", top)
	node.add_theme_constant_override("margin_right", left if right < 0 else right)
	node.add_theme_constant_override("margin_bottom", top if bottom < 0 else bottom)
	return node


static func panel(style: StyleBox) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", style)
	return node


static func spacer() -> Control:
	var node := Control.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Rond plein (avatar, voyant d'etat).
static func dot(color: Color, diameter := 12) -> Panel:
	var node := Panel.new()
	node.custom_minimum_size = Vector2(diameter, diameter)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", box(color, diameter))
	return node


## Pastille carree coloree qui sert d'icone d'appli, avec un pictogramme blanc si on en donne un.
static func app_icon(color: Color, side := 27, glyph: Texture2D = null) -> Control:
	var node := Panel.new()
	node.custom_minimum_size = Vector2(side, side)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", box(color, int(side * 0.28)))
	if glyph != null:
		var image := TextureRect.new()
		image.texture = glyph
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.set_anchors_preset(Control.PRESET_FULL_RECT)
		var inset := side * 0.2
		image.offset_left = inset
		image.offset_top = inset
		image.offset_right = -inset
		image.offset_bottom = -inset
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(image)
	return node


## Touche de clavier dessinee (kbd des maquettes).
static func key(text: String, size := 18) -> Label:
	var node := label(text, size, 700, INK)
	var style := box(WHITE, 9, BORDER, 2, Vector2(10, 2))
	style.border_width_bottom = 5
	node.add_theme_stylebox_override("normal", style)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return node


## Bouton du theme ; `kind` : "" (blanc borde), Primary, Danger, Ghost, Flat, Nav, Strip.
static func button(text: String, kind := "", icon: Texture2D = null) -> Button:
	var node := Button.new()
	node.text = text
	node.theme_type_variation = StringName(kind)
	node.focus_mode = Control.FOCUS_NONE
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if icon != null:
		node.icon = icon
		node.expand_icon = false
	return node


## Ligne de reglage : libelle a gauche, controle a droite, filet en bas (fenetres Parametres).
static func setting_row(text: String, control: Control, help := "", last := false) -> PanelContainer:
	var style := box(Color.TRANSPARENT, 0, Color.TRANSPARENT, 0, Vector2(24, 12))
	if not last:
		style.border_color = RULE_LIGHT
		style.border_width_bottom = 2
	var row := panel(style)
	row.custom_minimum_size.y = 72
	var line := hbox(18)
	row.add_child(line)
	var texts := vbox(2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_child(label(text, 22, 600))
	if help != "":
		var help_label := label(help, 19, 400, MUTED)
		help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(help_label)
	line.add_child(texts)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(control)
	return row


## Carte blanche bordee qui regroupe des lignes de reglage.
static func group() -> VBoxContainer:
	var card := panel(box(WHITE, 15, RULE, 2))
	var rows := vbox(0)
	card.add_child(rows)
	rows.set_meta("card", card)
	return rows


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = 21

	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())
	t.set_stylebox("panel", "Panel", StyleBoxEmpty.new())

	# Boutons : blanc borde par defaut, puis les variantes des maquettes.
	var focus := box(Color.TRANSPARENT, 12, GREEN, 3)
	focus.draw_center = false
	_button_type(t, "Button", box(WHITE, 12, BORDER, 2, Vector2(21, 10)), Color("EEF0F3"), Color("E2E5EA"), INK, 600)
	t.set_stylebox("focus", "Button", focus)
	_button_type(t, "Primary", box(GREEN, 12, GREEN, 0, Vector2(27, 12)), Color("33D66B"), Color("18B04D"), GREEN_INK, 700)
	_button_type(t, "Danger", box(RED, 12, RED, 0, Vector2(24, 10)), Color("EC4A55"), Color("C92A35"), ON_COLOR, 700)
	_button_type(t, "Ghost", box(Color.TRANSPARENT, 15, SWITCH_OFF, 2, Vector2(21, 10)), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.8), INK, 600)
	_button_type(t, "Flat", box(Color.TRANSPARENT, 12, Color.TRANSPARENT, 0, Vector2(18, 8)), RULE_LIGHT, RULE, INK, 600)
	_button_type(t, "Nav", box(Color.TRANSPARENT, 12, Color.TRANSPARENT, 0, Vector2(18, 8)), RULE_LIGHT, GREEN_SOFT, INK, 600)
	t.set_color("font_pressed_color", "Nav", GREEN_TEXT)
	t.set_color("font_hover_pressed_color", "Nav", GREEN_TEXT)
	t.set_color("icon_pressed_color", "Nav", GREEN_TEXT)
	_button_type(t, "Strip", box(Color.TRANSPARENT, 0, Color.TRANSPARENT, 0, Vector2(27, 15)), Color(INK, 0.04), Color(INK, 0.08), INK, 700)

	# Champs.
	var field := box(WHITE, 12, BORDER, 2, Vector2(15, 10))
	var field_focus := box(Color.TRANSPARENT, 12, GREEN, 3)
	field_focus.draw_center = false
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("read_only", type, box(PANEL, 12, RULE, 2, Vector2(15, 10)))
		t.set_stylebox("focus", type, field_focus)
		t.set_color("font_color", type, INK)
		t.set_color("font_placeholder_color", type, GREY)
		t.set_color("font_uneditable_color", type, MUTED)  # champs en lecture seule (sinon presque invisibles)
		t.set_color("caret_color", type, INK)
		t.set_color("selection_color", type, Color(GREEN, 0.3))
		t.set_color("font_selected_color", type, INK)

	# Listes deroulantes et leur menu.
	_button_type(t, "OptionButton", box(WHITE, 12, BORDER, 2, Vector2(15, 8)), Color("F7F8FA"), Color("EEF0F3"), INK, 400)
	t.set_stylebox("focus", "OptionButton", focus)
	t.set_constant("arrow_margin", "OptionButton", 12)
	t.set_stylebox("panel", "PopupMenu", box(WHITE, 12, BORDER, 2, Vector2(6, 6)))
	t.set_stylebox("hover", "PopupMenu", box(GREEN_SOFT, 8))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_color("font_disabled_color", "PopupMenu", SUBTLE)
	t.set_font_size("font_size", "PopupMenu", 21)
	t.set_constant("v_separation", "PopupMenu", 12)
	t.set_constant("item_start_padding", "PopupMenu", 12)
	t.set_icon("radio_checked", "PopupMenu", svg("<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'><circle cx='8' cy='8' r='5' fill='#1FCB5A'/></svg>"))
	t.set_icon("radio_unchecked", "PopupMenu", svg("<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'></svg>"))

	# Interrupteurs (CheckButton) : piste verte ou grise, rond blanc.
	var on := svg(_switch_svg("#1FCB5A", 45))
	for state in ["checked", "checked_mirrored"]:
		t.set_icon(state, "CheckButton", on)
		t.set_icon(state + "_disabled", "CheckButton", on)
	_neutral_icons(t)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(state, "CheckButton", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckButton", INK)
	t.set_color("font_hover_color", "CheckButton", INK)
	t.set_color("font_pressed_color", "CheckButton", INK)
	t.set_color("font_hover_pressed_color", "CheckButton", INK)

	# Curseurs : piste grise, partie remplie verte, poignee blanche.
	var track := box(RULE_LIGHT, 6)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := box(GREEN, 6)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grabber := svg("<svg xmlns='http://www.w3.org/2000/svg' width='28' height='28'><circle cx='14' cy='14' r='12' fill='#fff' stroke='#1FCB5A' stroke-width='3'/></svg>")
	t.set_icon("grabber", "HSlider", grabber)
	t.set_icon("grabber_highlight", "HSlider", grabber)
	t.set_icon("grabber_disabled", "HSlider", grabber)

	# Barres de defilement fines.
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, box(Color.TRANSPARENT, 6, Color.TRANSPARENT, 0, Vector2(3, 3)))
		t.set_stylebox("grabber", type, box(BORDER, 6))
		t.set_stylebox("grabber_highlight", type, box(SUBTLE, 6))
		t.set_stylebox("grabber_pressed", type, box(MUTED, 6))

	t.set_stylebox("background", "ProgressBar", box(RULE_LIGHT, 9))
	t.set_stylebox("fill", "ProgressBar", box(GREEN, 9))
	t.set_color("font_color", "ProgressBar", INK)  # le pourcentage, blanc par defaut sur fond clair

	t.set_stylebox("panel", "TooltipPanel", box(STRIP, 9, Color.TRANSPARENT, 0, Vector2(12, 8)))
	t.set_color("font_color", "TooltipLabel", ON_COLOR)
	t.set_font_size("font_size", "TooltipLabel", 18)

	_theme = t
	return t


## Icones dessinees dans une couleur neutre : refaites quand on change de mode.
static func _neutral_icons(t: Theme) -> void:
	t.set_icon("arrow", "OptionButton", svg("<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#%s' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'><path d='M6 9l6 6 6-6'/></svg>" % MUTED.to_html(false)))
	var off := svg(_switch_svg("#" + SWITCH_OFF.to_html(false), 18))
	for state in ["unchecked", "unchecked_mirrored"]:
		t.set_icon(state, "CheckButton", off)
		t.set_icon(state + "_disabled", "CheckButton", off)


static func _switch_svg(track: String, knob_x: int) -> String:
	return ("<svg xmlns='http://www.w3.org/2000/svg' width='66' height='36'><rect width='66' height='36' rx='18' fill='%s'/>" +
		"<circle cx='%d' cy='18' r='13.5' fill='#fff'/></svg>") % [track, knob_x + 3]


static func _button_type(t: Theme, type: String, normal: StyleBoxFlat, hover: Color, pressed: Color, text: Color, weight: int) -> void:
	if type not in ["Button", "OptionButton"]:
		t.set_type_variation(type, "Button")
	var hover_box: StyleBoxFlat = normal.duplicate()
	hover_box.bg_color = hover
	var pressed_box: StyleBoxFlat = normal.duplicate()
	pressed_box.bg_color = pressed
	var disabled_box: StyleBoxFlat = normal.duplicate()
	if normal.bg_color.a > 0.0 and type not in ["Button", "OptionButton"]:
		disabled_box.bg_color = RULE_LIGHT
		disabled_box.border_color = RULE_LIGHT
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hover_box)
	t.set_stylebox("pressed", type, pressed_box)
	t.set_stylebox("hover_pressed", type, pressed_box)
	t.set_stylebox("disabled", type, disabled_box)
	t.set_font("font", type, font(weight))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		t.set_color(state, type, text)
	t.set_color("font_disabled_color", type, SUBTLE)
	t.set_color("icon_disabled_color", type, SUBTLE)
	t.set_constant("h_separation", type, 12)
