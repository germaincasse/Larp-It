class_name Desktop
extends Control
## Le bureau du laptop du joueur pendant la phase de recherche.
##
## Experts : un bureau avec le navigateur, le bloc-notes et la consigne.
## Larpeur : la console de hack en plein ecran, sauf pendant la fenetre (a un moment au
## hasard) ou l'hote lui rend son PC (Game.larper_unlocked) : le meme bureau que les
## autres avec Wikipedia debloque, puis retour a la console.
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
var _encode_task := -1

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
## Larpeur pendant sa fenetre : va et vient entre son bureau et la console de hack.
@onready var _icon_hacks: Button = %IconHacks
@onready var _console_desktop: Button = _console.get_node(^"%DesktopButton")
@onready var _screen: Control = %Screen
@onready var _start_button: Button = %StartButton
@onready var _start_menu: Control = %StartMenu
@onready var _start_menu_name: Label = %StartMenuName
@onready var _start_leave: Button = %StartLeaveButton
@onready var _start_close: Button = %StartCloseButton
@onready var _start_stand: Button = %StartStandButton

## Bouton "Se lever" du menu Demarrer : la scene du CDI fait quitter le poste au joueur.
signal stand_up_requested


func _ready() -> void:
	browser = _browser_window.get_node("%Browser") as Browser
	browser.desktop = self
	# Une fenetre reduite ou fermee se rouvre par son icone de bureau.
	_icon_browser.pressed.connect(_browser_window.open)
	_icon_notepad.pressed.connect(_notepad_window.open)
	_icon_brief.pressed.connect(_brief_window.open)
	_icon_hacks.pressed.connect(_show_console.bind(true))
	_console_desktop.pressed.connect(_show_console.bind(false))
	Game.hack_received.connect(_on_hack_received)
	Game.brief_changed.connect(_on_brief_changed)
	_unlock_banner.visible = false
	_start_menu_name.text = Profile.player_name
	_start_button.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_start_menu.visible = not _start_menu.visible)
	_start_close.pressed.connect(_start_menu.hide)
	_start_leave.pressed.connect(Net.leave)
	_start_stand.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		_start_menu.hide()
		stand_up_requested.emit())


func _process(delta: float) -> void:
	if Game.phase == Game.Phase.RESEARCH and not Game.is_larper and is_visible_in_tree():
		_spy_timer -= delta
		# Regarde en grand : on n'attend pas la fin de la seconde en cours pour accelerer.
		if _spy_timer <= 0.0 or (Game.watched and _spy_timer > watched_interval):
			_spy_timer = watched_interval if Game.watched else spy_interval
			_send_screen_frame()
	var larper_pc := Game.is_larper and Game.larper_unlocked
	_icon_hacks.visible = larper_pc
	_console_desktop.visible = larper_pc
	if larper_pc and is_visible_in_tree():
		Game.larper_sat_down()
	# Larpeur sur son PC : l'horloge montre le temps qu'il lui reste avant de le rendre.
	var left := Game.time_left - Game.larper_pc_end if Game.is_larper and Game.larper_has_pc() else Game.time_left
	var seconds := ceili(left)
	_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
	var panic := Game.phase == Game.Phase.RESEARCH and seconds <= panic_seconds
	_clock.modulate = Color(1.0, 0.35, 0.3) if panic else Color.WHITE
	if panic and seconds != _last_beep_second and seconds > 0:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -8.0)


## Photographie la zone d'ecran du moniteur et l'envoie a l'hote, qui la transmet au
## larpeur. Une instance sans fenetre n affiche rien : elle n envoie rien.
func _send_screen_frame() -> void:
	if DisplayServer.get_name() == "headless" or _encoding:
		return
	var shot := capture_screen()
	if shot == null:
		return
	var shot_size := shot.get_size()
	var width := watched_width if Game.watched else spy_width
	var quality := spy_quality
	# Reduction et compression dans un autre fil : le jeu ne saccade pas quand on est regarde.
	_encoding = true
	_encode_task = WorkerThreadPool.add_task(func() -> void:
		shot.resize(width, maxi(width * shot_size.y / shot_size.x, 1), Image.INTERPOLATE_BILINEAR)
		shot.convert(Image.FORMAT_RGB8)
		_on_frame_encoded.call_deferred(shot.save_jpg_to_buffer(quality)))


## Image de la zone d'ecran du moniteur telle qu'affichee a la derniere image, ou null
## (bureau cache, sans fenetre). Ne part nulle part : c'est l'appelant qui decide.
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


func _on_frame_encoded(jpg: PackedByteArray) -> void:
	_finish_encode_task()
	Game.send_screen(jpg)


## Rend la tache d'encodage au gestionnaire de threads. Une tache lancee doit toujours
## etre recuperee : laissee en plan, elle fait planter le jeu a la fermeture.
func _finish_encode_task() -> void:
	if _encode_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_encode_task)
		_encode_task = -1
	_encoding = false


func _exit_tree() -> void:
	_finish_encode_task()


## Met le bureau dans l'etat de depart selon le role du joueur local.
## A appeler quand la phase de recherche commence (c'est la scene du CDI qui le fait).
func start_session() -> void:
	# Le navigateur cache met une seconde ou deux a demarrer : on le lance des maintenant.
	if DisplayServer.get_name() != "headless":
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
	elif Game.is_larper and not Game.larper_unlocked and not _console.visible \
			and Game.phase == Game.Phase.RESEARCH:
		# Fenetre finie : retour a la console de hack jusqu'a la fin de la recherche.
		_console.visible = true
		Sfx.play("hack_recv", -4.0)


func _show_console(on: bool) -> void:
	Sfx.play("ui_click")
	_console.visible = on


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


