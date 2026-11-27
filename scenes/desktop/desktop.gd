class_name Desktop
extends Control
## Le bureau du laptop du joueur pendant la phase de recherche.
##
## Experts : un bureau avec le navigateur, le bloc-notes et la consigne.
## Larpeur : la console de hack en plein ecran, puis, quand l'hote lui rend son PC
## (Game.larper_unlocked), le meme bureau que les autres avec Wikipedia debloque.
##
## Les hacks recus arrivent ici (Game.hack_received) : les effets "OVERLAY" sont
## ajoutes dans `hack_layer`, les effets "PAGE" sont confies au navigateur.

## Secondes restantes a partir desquelles l'horloge passe au rouge et bipe.
@export var panic_seconds: int = 10

@export_group("Ecran vu par le larpeur")
## Secondes entre deux images de l'ecran envoyees au larpeur.
@export var spy_interval: float = 1.0
## Largeur de l'image envoyee, en pixels. Plus c'est grand, plus ca pese sur le reseau.
@export var spy_width: int = 440
## Qualite de compression de l'image, de 0.1 (moche et leger) a 1.
@export_range(0.1, 1.0) var spy_quality: float = 0.55
## Quand le larpeur regarde cet ecran en grand : secondes entre deux images.
@export var watched_interval: float = 0.08
## Quand le larpeur regarde cet ecran en grand : largeur de l'image, en pixels.
@export var watched_width: int = 880

var browser: Browser

var _last_beep_second := -1
var _spy_timer := 0.0
var _encoding := false

@onready var hack_layer: Control = %HackLayer
@onready var windows: Control = %Windows

@onready var _browser_window: OsWindow = %BrowserWindow
@onready var _notepad_window: OsWindow = %NotepadWindow
@onready var _brief_window: OsWindow = %BriefWindow
@onready var _console: HackConsole = %HackConsole
@onready var _unlock_banner: Control = %UnlockBanner
@onready var _clock: Label = %Clock
@onready var _icon_browser: Button = %IconBrowser
@onready var _icon_notepad: Button = %IconNotepad
@onready var _icon_brief: Button = %IconBrief
@onready var _task_browser: Button = %TaskBrowser
@onready var _task_notepad: Button = %TaskNotepad
@onready var _task_brief: Button = %TaskBrief
@onready var _screen: Control = %Screen
@onready var _start_button: Button = %StartButton
@onready var _start_menu: Control = %StartMenu
@onready var _start_menu_name: Label = %StartMenuName
@onready var _start_leave: Button = %StartLeaveButton
@onready var _start_close: Button = %StartCloseButton


func _ready() -> void:
	browser = _browser_window.get_node("%Browser") as Browser
	browser.desktop = self
	_bind_window(_browser_window, _icon_browser, _task_browser)
	_bind_window(_notepad_window, _icon_notepad, _task_notepad)
	_bind_window(_brief_window, _icon_brief, _task_brief)
	Game.hack_received.connect(_on_hack_received)
	Game.brief_changed.connect(_on_brief_changed)
	_unlock_banner.visible = false
	_start_menu_name.text = Profile.player_name
	_start_button.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_start_menu.visible = not _start_menu.visible)
	_start_close.pressed.connect(_start_menu.hide)
	_start_leave.pressed.connect(Net.leave)


func _process(delta: float) -> void:
	if Game.phase == Game.Phase.RESEARCH and not Game.is_larper and is_visible_in_tree():
		_spy_timer -= delta
		# Regarde en grand : on n'attend pas la fin de la seconde en cours pour accelerer.
		if _spy_timer <= 0.0 or (Game.watched and _spy_timer > watched_interval):
			_spy_timer = watched_interval if Game.watched else spy_interval
			_send_screen_frame()
	var seconds := ceili(Game.time_left)
	_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
	var panic := Game.phase == Game.Phase.RESEARCH and seconds <= panic_seconds
	_clock.modulate = Color(1.0, 0.35, 0.3) if panic else Color.WHITE
	if panic and seconds != _last_beep_second and seconds > 0:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -8.0)


## Photographie la zone d'ecran du moniteur et l'envoie a l'hote, qui la transmet au
## larpeur. Les bots lances sans fenetre n'affichent rien : ils n'envoient rien.
func _send_screen_frame() -> void:
	if DisplayServer.get_name() == "headless" or _encoding:
		return
	var frame := get_viewport().get_texture().get_image()
	if frame == null or frame.is_empty():
		return
	var area := Rect2i(get_viewport_transform() * _screen.get_global_rect()).intersection(
		Rect2i(Vector2i.ZERO, frame.get_size()))
	if area.size.x < 16 or area.size.y < 16:
		return
	var shot := frame.get_region(area)
	var width := watched_width if Game.watched else spy_width
	var quality := spy_quality
	# Reduction et compression dans un autre fil : le jeu ne saccade pas quand on est regarde.
	_encoding = true
	WorkerThreadPool.add_task(func() -> void:
		shot.resize(width, maxi(width * area.size.y / area.size.x, 1), Image.INTERPOLATE_BILINEAR)
		shot.convert(Image.FORMAT_RGB8)
		_on_frame_encoded.call_deferred(shot.save_jpg_to_buffer(quality)))


func _on_frame_encoded(jpg: PackedByteArray) -> void:
	_encoding = false
	Game.send_screen(jpg)


## Met le bureau dans l'etat de depart selon le role du joueur local.
## A appeler quand la phase de recherche commence (c'est la scene du CDI qui le fait).
func start_session() -> void:
	# Le navigateur cache met une seconde ou deux a demarrer : on le lance des maintenant.
	if DisplayServer.get_name() != "headless" and not Args.has("bot"):
		HiddenBrowser.start()
	var waiting_larper := Game.is_larper and not Game.larper_unlocked
	_console.visible = waiting_larper
	browser.wikipedia_unlocked = Game.is_larper
	if waiting_larper:
		return
	_brief_window.open()
	_browser_window.open()
	browser.go_home()


func _on_brief_changed() -> void:
	if Game.is_larper and Game.larper_unlocked and _console.visible:
		_unlock_larper()


## Le larpeur recupere son PC : il decouvre son sujet et Wikipedia s'ouvre.
func _unlock_larper() -> void:
	_console.visible = false
	Sfx.play("ui_startup")
	browser.wikipedia_unlocked = true
	_brief_window.open()
	_browser_window.open()
	browser.reset()
	_unlock_banner.visible = true
	_unlock_banner.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(_unlock_banner, "modulate:a", 0.0, 0.6)
	tween.tween_callback(_unlock_banner.hide)


func _on_hack_received(hack_id: StringName, hack_seed: int) -> void:
	var definition := Game.catalog.find(hack_id)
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


## Relie une fenetre a son icone de bureau et a son bouton de barre des taches.
func _bind_window(window: OsWindow, icon: Button, task_button: Button) -> void:
	icon.pressed.connect(window.open)
	task_button.toggled.connect(func(pressed: bool) -> void:
		if pressed:
			window.open()
		else:
			window.minimize())
	window.visibility_changed.connect(func() -> void:
		task_button.set_pressed_no_signal(window.visible))
	task_button.set_pressed_no_signal(window.visible)
