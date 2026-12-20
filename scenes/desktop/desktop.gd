class_name Desktop
extends Control
## Le bureau du laptop du joueur pendant la phase de recherche.
##
## Experts : un bureau avec le navigateur, le bloc-notes et la consigne.
## Larpeur : le meme bureau, avec en plus l'application Hacks (HackConsole) et sans le
## navigateur, sauf pendant la fenetre (a un moment au hasard) ou l'hote le lui rend
## (Game.larper_unlocked). Pendant les exposes, ce bureau revient en entier sur son telephone
## tourne (Phone, start_phone_session).
##
## Les hacks recus arrivent ici (Game.hack_received) : les effets "OVERLAY" sont
## ajoutes dans `hack_layer`, les effets "PAGE" sont confies au navigateur.

## Secondes restantes a partir desquelles l'horloge passe au rouge et bipe.
@export var panic_seconds: int = 10

@export_group("Ecran vu par le larpeur")
## Secondes au moins entre deux envois de la place des fenetres (seulement si elle a change).
@export var layout_interval: float = 0.5
## Pareil quand le larpeur regarde cet ecran en grand.
@export var watched_layout_interval: float = 0.15
## La place des fenetres voyage sans garantie d'arrivee : elle repart apres ce delai en
## secondes, meme sans changement, pour qu'un paquet perdu ne fige pas l'ecran du larpeur.
@export var layout_refresh: float = 3.0
## Secondes entre deux verifications du contenu (page, notes, consigne). Envoye seulement
## s'il a change, donc au plus deux fois par seconde avec 0.5.
@export var page_interval: float = 0.5
## Regarde en grand pendant un hack : secondes entre deux images de l'ecran, leur largeur en
## pixels et leur qualite JPEG (0..1). Une image doit tenir dans Game.MAX_HACK_FRAME_BYTES.
@export var hack_frame_interval: float = 0.2
@export var hack_frame_width: int = 480
@export var hack_frame_quality: float = 0.5

@export_group("Ordinateur partage (mode equipes)")
## Secondes entre deux envois de sa souris et de la place des fenetres a ses coequipiers
## (seulement si elles ont change).
@export var team_interval: float = 0.066
## Vitesse a laquelle la souris d'un coequipier rattrape sa derniere position recue.
@export var team_cursor_smoothing: float = 18.0
@export_group("")

## Fleche des curseurs du jeu (cursor_theme.tres) et sa pointe, pour la souris des coequipiers.
const CURSOR_TEXTURE := preload("res://assets/ui/cursors/arrow.svg")
const CURSOR_HOTSPOT := Vector2(6, 3)
const SLIDES_ICON := preload("res://assets/icons/apps/slides.svg")
const HELP_ICON := preload("res://assets/icons/apps/help.svg")
const HACK_ICON := preload("res://assets/icons/apps/hack.svg")

var browser: Browser
## Application Pointless : les diapositives de l'expose.
var slides := SlidesApp.new()
## Application Help : un tutoriel par outil du bureau.
var help := HelpApp.new()

var _last_beep_second := -1
var _layout_timer := 0.0
var _layout_age := 0.0
var _page_timer := 0.0
var _frame_timer := 0.0
var _sent_layout := PackedInt32Array()
var _sent_page_key: Array = []
## Numero de la page affichee : change a chaque navigation (voir ScreenState).
var _page_id := 0
var _page_url := ""
## (mode equipes) Souris des coequipiers sur l'ecran : id -> [fleche avec son nom, position visee 0..1].
var _team_cursors: Dictionary = {}
var _team_layer := Control.new()
var _team_timer := 0.0
var _sent_cursor := Vector2.INF
## Fenetres et defilement (en pixels) tels qu'envoyes ou recus en dernier.
var _team_key: Array = []
## Une page qui arrive d'un coequipier : ne pas la lui renvoyer.
var _from_team := false
## Diaporama modifie ici, pas encore envoye aux coequipiers (au plus une fois par team_interval).
var _deck_dirty := false
var _deck_wait := 0.0
var _slides_window: OsWindow = (preload("res://scenes/desktop/os_window.tscn") as PackedScene).instantiate()
var _help_window: OsWindow = (preload("res://scenes/desktop/os_window.tscn") as PackedScene).instantiate()
var _hacks_window: OsWindow = (preload("res://scenes/desktop/os_window.tscn") as PackedScene).instantiate()
var _console: HackConsole = (preload("res://scenes/desktop/hack_console/hack_console.tscn") as PackedScene).instantiate()
## (larpeur, pendant la recherche) Son PC n'a pas le navigateur : il ne peut pas chercher son sujet.
var _browser_locked := false
var _icon_slides: Button

@onready var hack_layer: Control = %HackLayer
@onready var windows: Control = %Windows

@onready var _browser_window: OsWindow = %BrowserWindow
@onready var _notepad_window: OsWindow = %NotepadWindow
@onready var _brief_window: OsWindow = %BriefWindow
@onready var _unlock_banner: Control = %UnlockBanner
@onready var _clock: Label = %Clock
@onready var _icon_browser: Button = %IconBrowser
@onready var _icon_notepad: Button = %IconNotepad
@onready var _icon_brief: Button = %IconBrief
## (larpeur) Son application Hacks.
@onready var _icon_hacks: Button = %IconHacks
@onready var _screen: Control = %Screen
@onready var _start_button: Button = %StartButton
@onready var _start_menu: Control = %StartMenu
@onready var _start_menu_name: Label = %StartMenuName
@onready var _start_leave: Button = %StartLeaveButton
@onready var _start_close: Button = %StartCloseButton
## Fin de recherche anticipee : quand tous l'ont enfonce, les exposes arrivent (Game.research_ready).
@onready var _ready_button: Button = %ReadyButton


func _ready() -> void:
	browser = _browser_window.get_node("%Browser") as Browser
	browser.desktop = self
	_add_slides_app()  # avant de brancher les icones : la sienne est une copie de celle de la consigne
	# Une fenetre reduite ou fermee se rouvre par son icone de bureau.
	_icon_browser.pressed.connect(_browser_window.open)
	_icon_notepad.pressed.connect(_notepad_window.open)
	_icon_brief.pressed.connect(_brief_window.open)
	_add_hacks_app()
	Game.hack_received.connect(_on_hack_received)
	Game.brief_changed.connect(_on_brief_changed)
	# Peut-etre le larpeur, qui a tout oublie en revenant : tout le monde renvoie son ecran.
	Game.player_returned.connect(func(_old_id: int, _new_id: int) -> void: _forget_sent_screen())
	_unlock_banner.visible = false
	_start_menu_name.text = Profile.player_name
	_start_button.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		PlayerPicture.put(%UserIcon, Net.local_id())
		_start_menu.visible = not _start_menu.visible)
	_start_close.pressed.connect(_start_menu.hide)
	_ready_button.toggled.connect(func(on: bool) -> void:
		Sfx.play("ui_click")
		Game.set_research_ready(on))
	Game.research_ready_changed.connect(_refresh_ready)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh_ready())
	_refresh_ready()
	_start_leave.pressed.connect(func() -> void:
		_start_menu.hide()
		ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), Net.leave))
	# Ordinateur partage : souris des coequipiers par-dessus tout l'ecran.
	_team_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_team_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(_team_layer)
	browser.navigation_started.connect(func(url: String) -> void:
		if _in_team() and not _from_team:
			Game.send_team_screen(&"url", url))
	Game.team_screen.connect(_on_team_screen)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _clear_team_cursors())


func _process(delta: float) -> void:
	if _shares_screen():
		_share_screen(delta)
	if _in_team():
		_share_with_team(delta)
	_team_layer.visible = not _browser_locked
	for entry: Array in _team_cursors.values():
		var arrow := entry[0] as Control
		arrow.position = arrow.position.lerp(entry[1] * _screen.size - CURSOR_HOTSPOT, 1.0 - exp(-team_cursor_smoothing * delta))
	_icon_hacks.visible = Game.is_larper and Game.phase == Game.Phase.RESEARCH
	_icon_browser.visible = not _browser_locked
	# Relu ici : ce bureau existe des le salon, avant que l'hote coche Slides. La fenetre, elle,
	# existe toujours : ScreenState compte quatre fenetres.
	_icon_slides.visible = Game.slides_on()
	if Game.is_larper and Game.larper_unlocked and is_visible_in_tree():
		Game.larper_sat_down()
	# Larpeur avec le navigateur : l'horloge montre le temps qu'il lui reste avant de le rendre.
	var left := Game.time_left - Game.larper_pc_end if Game.is_larper and Game.larper_has_pc() else Game.time_left
	var seconds := ceili(left)
	_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
	var panic := Game.phase == Game.Phase.RESEARCH and seconds <= panic_seconds
	Office.tint(_clock, Office.RED_TEXT if panic else Office.INK)
	if panic and seconds != _last_beep_second and seconds > 0:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -8.0)


## L'ecran se reconstruit chez le larpeur (ScreenMirror) a partir de petits messages : seuls
## les experts humains en envoient, pendant la recherche, tant que le bureau est sous leurs
## yeux. Le larpeur invente lui-meme l'ecran des bots (BotScreenSim) : rien ne part d'un bot.
func _shares_screen() -> bool:
	return Game.phase == Game.Phase.RESEARCH and not Game.is_larper and not Args.has("bot") \
		and is_visible_in_tree()


func _share_screen(delta: float) -> void:
	_layout_timer -= delta
	_layout_age += delta
	_page_timer -= delta
	# Regarde en grand : on n'attend pas la fin de l'intervalle en cours pour accelerer.
	if _layout_timer <= 0.0 or (Game.watched and _layout_timer > watched_layout_interval):
		_layout_timer = watched_layout_interval if Game.watched else layout_interval
		_send_layout_if_changed()
	if _page_timer <= 0.0:
		_page_timer = page_interval
		_send_page_if_changed()
	_frame_timer -= delta
	if Game.watched and _frame_timer <= 0.0 and get_tree().get_first_node_in_group(&"active_hacks") != null:
		_frame_timer = hack_frame_interval
		_send_hack_frame()


## Le hack ne se reconstruit pas chez le larpeur : on lui envoie l'ecran en petite image,
## avec la souris (le curseur materiel n'apparait pas dans la capture).
func _send_hack_frame() -> void:
	var shot := capture_screen()
	if shot == null:
		return
	shot.resize(hack_frame_width, maxi(roundi(shot.get_height() * float(hack_frame_width) / shot.get_width()), 1), Image.INTERPOLATE_BILINEAR)
	var jpg := shot.save_jpg_to_buffer(hack_frame_quality)
	if jpg.size() <= Game.MAX_HACK_FRAME_BYTES:
		Game.send_hack_frame(jpg, _screen.get_local_mouse_position() / _screen.size)


## Place des fenetres et defilement du navigateur (ScreenState.make_layout).
## Fenetre et icone de l'application Pointless, faites ici (comme les autres, mais sans scene a
## elle) : icone copiee sur celle du bloc-notes. Une image cliquee dans les resultats d'images
## du navigateur va dans la diapositive en cours.
func _add_slides_app() -> void:
	_slides_window.title = "Pointless"
	_slides_window.icon = SLIDES_ICON
	_slides_window.min_window_size = Vector2(960, 560)
	_slides_window.size = Vector2(1360, 740)
	_slides_window.get_node(^"%Content").add_child(slides)
	windows.add_child(_slides_window)
	_icon_slides = _icon_brief.duplicate() as Button
	_icon_slides.unique_name_in_owner = false
	_icon_slides.text = "Pointless"
	_icon_slides.icon = SLIDES_ICON
	_icon_slides.pressed.connect(_slides_window.open)
	_icon_brief.add_sibling(_icon_slides)
	browser.image_picked.connect(func(url: String, thumb: String) -> void:
		_slides_window.open()
		slides.add_image(url, thumb))
	slides.edited.connect(func() -> void: _deck_dirty = true)
	# "Add image" : Glouglou, ou l'on cherche des images (sans quitter des resultats d'images deja la).
	slides.image_search_requested.connect(func() -> void:
		_browser_window.open()
		if not browser.current_url.begins_with(Browser.GLOUGLOU_IMAGES):
			browser.go_home())
	_add_help_app(_icon_slides)


## Fenetre et icone de l'aide, faites comme celles de Pointless (pas dans _window_list : ni
## partagee entre coequipiers, ni montree au larpeur). Le bouton "Help" de Pointless l'ouvre a sa page.
func _add_help_app(after: Button) -> void:
	_help_window.title = "Help"
	_help_window.icon = HELP_ICON
	_help_window.min_window_size = Vector2(640, 420)
	_help_window.size = Vector2(900, 580)
	_help_window.get_node(^"%Content").add_child(help)
	windows.add_child(_help_window)
	var icon := _icon_brief.duplicate() as Button
	icon.unique_name_in_owner = false
	icon.text = "Help"
	icon.icon = HELP_ICON
	icon.pressed.connect(_help_window.open)
	after.add_sibling(icon)
	slides.help_requested.connect(func() -> void:
		help.show_topic("Pointless")
		_help_window.open())


## (larpeur) Fenetre de la console de hack : une application comme les autres, ni partagee entre
## coequipiers ni montree a personne (pas dans _window_list).
func _add_hacks_app() -> void:
	_hacks_window.title = "Hacks"
	_hacks_window.icon = HACK_ICON
	_hacks_window.size = Vector2(1400, 780)
	var content := _hacks_window.get_node(^"%Content") as MarginContainer
	for side in ["left", "top", "right", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 0 if side == "top" else 8)
	content.add_child(_console)
	windows.add_child(_hacks_window)
	_icon_hacks.pressed.connect(_hacks_window.open)


## Les fenetres, dans l'ordre des messages d'ecran (ScreenState) : navigateur, bloc-notes,
## consigne, diapositives (le miroir du larpeur n'a pas la derniere : il l'ignore).
func _window_list() -> Array[OsWindow]:
	return [_browser_window, _notepad_window, _brief_window, _slides_window]


func _current_layout() -> PackedInt32Array:
	var bar := browser.scroll.get_v_scroll_bar()
	var scrollable := bar.max_value - bar.page
	var ratio := browser.scroll.scroll_vertical / scrollable if scrollable > 0.0 else 0.0
	var screen_windows: Array[Control] = []
	screen_windows.assign(_window_list())
	return ScreenState.make_layout(windows.size, screen_windows, ratio, _page_id)


func _send_layout_if_changed() -> void:
	var layout := _current_layout()
	if layout == _sent_layout and _layout_age < layout_refresh:
		return
	_sent_layout = layout
	_layout_age = 0.0
	Game.send_screen_layout(layout)


## Le contenu ne repart que s'il a change. La cle compare peu de choses (adresse, type de
## page, notes...) : construire le message complet a chaque verification couterait plus cher.
func _send_page_if_changed() -> void:
	var view := browser.get_screen_view()
	var url_key := "%s|%s" % [view["kind"], browser.current_url]
	if url_key != _page_url:
		_page_url = url_key
		_page_id = posmod(_page_id + 1, ScreenState.PAGE_ID_MODULO)
	var results: Array = view.get("results", [])
	var key: Array = [_page_id, view["address"], view.get("query", ""), results.size(),
		Game.notes.hash(), Game.theme, Game.subject]
	if key == _sent_page_key:
		return
	_sent_page_key = key
	Game.send_screen_page(ScreenState.make_page(_page_id, view, Game.notes, Game.theme, Game.subject))


## Image de la zone d'ecran du moniteur telle qu'affichee a la derniere image, ou null
## (bureau cache, sans fenetre). Ne part nulle part : c'est l'appelant qui decide.
## Sert a l'image fixe laissee sur le laptop quand le joueur se leve (CdiPhase) et aux
## images du hack envoyees au larpeur qui regarde en grand (_send_hack_frame).
func capture_screen() -> Image:
	if DisplayServer.get_name() == "headless" or not is_visible_in_tree():
		return null
	var frame := get_viewport().get_texture().get_image()
	if frame == null or frame.is_empty():
		return null
	var area := Rect2i(get_viewport_transform() * _screen.get_global_rect()).intersection(
		Rect2i(Vector2i.ZERO, frame.get_size()))
	if area.size.x < 16 or area.size.y < 16:
		return null
	return frame.get_region(area)


## Met le bureau dans l'etat de depart selon le role du joueur local.
## A appeler quand la phase de recherche commence (c'est la scene du CDI qui le fait).
func start_session() -> void:
	_forget_sent_screen()  # nouvelle manche : le larpeur a tout oublie
	# Le navigateur cache met une seconde ou deux a demarrer : on le lance des maintenant.
	if DisplayServer.get_name() != "headless" and not Args.has("bot"):
		HiddenBrowser.start()
	_browser_locked = Game.is_larper and not Game.larper_unlocked
	# Wikipedia ouvert a tous (playtest du 2026-12-18 : la recherche est deja assez dure).
	browser.wikipedia_unlocked = true
	_brief_window.open()
	if _browser_locked:
		_browser_window.hide()
	else:
		_browser_window.open()
		browser.go_home()
	if Game.is_larper:
		_hacks_window.open()
	else:
		_hacks_window.hide()


## (larpeur, pendant les exposes) Le meme bureau sur son telephone tourne (Phone) : sans console de
## hack, Wikipedia ouvert, pour chercher le sujet qu'il vient de decouvrir.
func start_phone_session() -> void:
	if DisplayServer.get_name() != "headless" and not Args.has("bot"):
		HiddenBrowser.start()
	# Flux du PC vers le telephone : l'ecran seul, sans le cadre du laptop.
	for frame: Control in [$Bezel, $Webcam, $WebcamLed]:
		frame.visible = false
	$Bezel.screen = null
	_screen.set_offsets_preset(Control.PRESET_FULL_RECT)
	browser.wikipedia_unlocked = true
	_brief_window.open()
	_browser_window.open()
	# Son sujet deja cherche sur Glouglou : la batterie ne part pas a le taper.
	if Game.subject.strip_edges().is_empty():
		browser.go_home()
	else:
		browser.search(Game.subject)


## L'ecran repart en entier vers le larpeur, meme s'il n'a pas change.
func _forget_sent_screen() -> void:
	_sent_layout = PackedInt32Array()
	_sent_page_key = []
	_layout_timer = 0.0
	_page_timer = 0.0


func _on_brief_changed() -> void:
	if Game.is_larper and Game.larper_unlocked and _browser_locked:
		_unlock_larper()
	elif Game.is_larper and not Game.larper_unlocked and not _browser_locked \
			and Game.phase == Game.Phase.RESEARCH:
		# Fenetre finie : plus de navigateur jusqu'a la fin de la recherche.
		_browser_locked = true
		_browser_window.close()
		Sfx.play("hack_recv", -4.0)


## Le larpeur recupere le navigateur : il decouvre son sujet et Wikipedia s'ouvre.
func _unlock_larper() -> void:
	_browser_locked = false
	Sfx.play("ui_startup")
	browser.wikipedia_unlocked = true
	_brief_window.open()
	_browser_window.open()
	if Game.teammates().is_empty():  # ordinateur partage : il retrouve la page de son equipe
		browser.reset()
	_unlock_banner.visible = true
	_unlock_banner.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(_unlock_banner, "modulate:a", 0.0, 0.6)
	tween.tween_callback(_unlock_banner.hide)


func _on_hack_received(hack_id: StringName, hack_seed: int) -> void:
	var definition := Game.hack_def(hack_id)
	if definition == null or definition.scene == null or not Game.has_computer():
		return
	Sfx.play("hack_recv", -4.0)
	if definition.kind == HackDef.Kind.PAGE:
		_browser_window.open()
		browser.add_page_hack(definition, hack_seed)
		return
	var effect := definition.scene.instantiate() as HackEffect
	if effect == null:
		return
	effect.setup(self, browser, definition, hack_seed)
	hack_layer.add_child(effect)


# --- Ordinateur partage (mode equipes) ---------------------------------------------
# Chaque coequipier garde sa machine, mais tout ce qui se voit est recopie chez les autres :
# la page ouverte (chacun la charge lui-meme, seule l'adresse voyage), la place des fenetres,
# le defilement, et sa souris avec son nom. Les notes restent a chacun (son pense-bete).

## Ordinateur partage avec des coequipiers humains, pendant la recherche (les bots n'ont pas d'ecran).
func _in_team() -> bool:
	return Game.phase == Game.Phase.RESEARCH and not Game.teammates().is_empty() and not Args.has("bot")


func _share_with_team(delta: float) -> void:
	_team_timer -= delta
	if _team_timer > 0.0:
		return
	_team_timer = team_interval
	# Sa souris de 0 a 1 sur l'ecran ; hors de l'ecran ou debout dans la salle : cachee chez les autres.
	# Le larpeur sans navigateur envoie la sienne aussi : son coequipier ne doit pas le deviner.
	var cursor := -Vector2.ONE
	if is_visible_in_tree() and _screen.size.x > 0.0 and _screen.size.y > 0.0:
		var at := _screen.get_local_mouse_position() / _screen.size
		if Rect2(0.0, 0.0, 1.0, 1.0).has_point(at):
			cursor = at
	if cursor != _sent_cursor:
		_sent_cursor = cursor
		Game.send_team_screen(&"cursor", cursor)
	# Diaporama entier, au plus 4 fois par seconde (chaque touche tapee le change).
	# shortcut: le dernier qui ecrit gagne ; deux coequipiers dans la meme case au meme moment se coupent la parole.
	_deck_wait -= team_interval
	if _deck_dirty and _deck_wait <= 0.0:
		_deck_dirty = false
		_deck_wait = 0.25
		Game.send_team_screen(&"deck", Game.slides)
	if _browser_locked:
		return  # sans navigateur, ses fenetres fermeraient celui de son coequipier
	# Defilement compare en pixels : une page qui finit de charger change le pourcentage sans
	# que personne n'ait bouge, et ne doit pas ramener l'autre en arriere.
	var key := _team_key_now()
	if key != _team_key:
		_team_key = key
		Game.send_team_screen(&"layout", _current_layout())


func _team_key_now() -> Array:
	var key: Array = [browser.scroll.scroll_vertical]
	for window: Control in _window_list():
		key.append_array([window.visible, window.get_index(), window.position.round(), window.size.round()])
	return key


func _on_team_screen(player_id: int, kind: StringName, value: Variant) -> void:
	if Args.has("bot"):
		return
	match kind:
		&"cursor":
			_show_team_cursor(player_id, value)
		&"url":
			if value != browser.current_url and Browser.is_shareable_url(value):
				_from_team = true
				browser.navigate(value)
				_from_team = false
		&"layout":
			_apply_team_layout(ScreenState.read_layout(value))
		&"deck":
			slides.apply_team_deck(value)


## Les fenetres prennent la place de celles du coequipier, a l'echelle de cet ecran.
func _apply_team_layout(layout: Dictionary) -> void:
	if layout.is_empty() or _browser_locked:
		return  # larpeur sans navigateur : celui du coequipier ne doit pas s'ouvrir chez lui
	var ratio := windows.size / Vector2(layout["area"])
	var states: Array = layout["windows"]
	var list := _window_list()
	for i in list.size():
		var rect: Rect2 = states[i]["rect"]
		if bool(states[i]["visible"]) and not list[i].visible:
			list[i].open()
		elif not bool(states[i]["visible"]) and list[i].visible:
			list[i].close()
		list[i].position = rect.position * ratio
		list[i].size = rect.size * ratio
	# Ordre d'empilement : seulement s'il differe, move_to_front passerait devant les popups des hacks.
	var wanted: Array = range(list.size())
	wanted.sort_custom(func(a: int, b: int) -> bool: return int(states[a]["rank"]) < int(states[b]["rank"]))
	var current: Array = range(list.size())
	current.sort_custom(func(a: int, b: int) -> bool: return list[a].get_index() < list[b].get_index())
	if current != wanted:
		for i: int in wanted:
			list[i].move_to_front()
	var bar := browser.scroll.get_v_scroll_bar()
	browser.scroll.scroll_vertical = roundi(float(layout["scroll"]) * maxf(bar.max_value - bar.page, 0.0))
	_team_key = _team_key_now()  # deja a jour : rien a lui renvoyer


## Sa fleche, a sa couleur, avec son nom a cote. `at` negatif : il n'est pas sur l'ecran.
func _show_team_cursor(player_id: int, at: Vector2) -> void:
	if not _team_cursors.has(player_id):
		var arrow := TextureRect.new()
		arrow.texture = CursorTheme.tinted(CURSOR_TEXTURE, Net.player_color(player_id))
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tag := Office.label(Net.player_name(player_id), 18, 600, Office.ON_COLOR)
		tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tag.add_theme_stylebox_override("normal", Office.box(Net.player_text_color(player_id), 9, Color.TRANSPARENT, 0, Vector2(9, 2)))
		tag.position = Vector2(36, 40)
		arrow.add_child(tag)
		_team_layer.add_child(arrow)
		arrow.position = at * _screen.size - CURSOR_HOTSPOT
		_team_cursors[player_id] = [arrow, at]
	var entry: Array = _team_cursors[player_id]
	var arrow := entry[0] as Control
	# Il revient sur l'ecran : sa fleche apparait la ou il est, sans glisser depuis l'ancienne place.
	if not arrow.visible and at.x >= 0.0:
		arrow.position = at * _screen.size - CURSOR_HOTSPOT
	arrow.visible = at.x >= 0.0
	entry[1] = at


func _clear_team_cursors() -> void:
	for entry: Array in _team_cursors.values():
		(entry[0] as Node).queue_free()
	_team_cursors.clear()
	_sent_cursor = Vector2.INF
	_team_key = []


## Bouton Ready : enfonce si le joueur local est pret, et combien le sont deja (seulement en recherche,
## et pas sur le telephone du larpeur pendant les exposes).
func _refresh_ready() -> void:
	var shown := Game.phase == Game.Phase.RESEARCH and not Game.is_spectating()
	_ready_button.visible = shown
	_ready_button.get_parent().get_node(^"ReadySeparator").visible = shown
	if not shown:
		return
	_ready_button.set_pressed_no_signal(Net.local_id() in Game.research_ready)
	var total := Game.active_ids().size()
	var count := Game.research_ready.size()
	_ready_button.text = tr("Ready") if count == 0 else "%s %d/%d" % [tr("Ready"), count, total]
