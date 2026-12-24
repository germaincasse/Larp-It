extends Node
## Scene principale : affiche l'ecran qui correspond a l'etat du jeu.
##   pas de session reseau          -> menu
##   LOBBY, INTRO, RESEARCH         -> le CDI (salle des PC)
##   TALK_INTRO ... FINAL           -> la scene de conference
## Les ecrans sont des scenes completes, remplacees avec un fondu.

## Ecrans du jeu : des chemins et pas des PackedScene, sinon ils se chargeraient avec cette scene,
## avant que l'ecran de chargement puisse s'afficher (_preload).
@export_file("*.tscn") var menu_scene: String
@export_file("*.tscn") var cdi_scene: String
@export_file("*.tscn") var stage_scene: String
## Curseurs du jeu (fleche, main, redimensionnement...), a la couleur du joueur.
@export var cursor_theme: CursorTheme
## Duree du fondu au noir entre deux ecrans, en secondes.
@export var fade_time: float = 0.25
## Volume des musiques, en dB.
@export var music_db: float = -14.0
## Volume de la musique des presentations, en dB : plus bas, pour ne pas couvrir l'orateur.
@export var talk_music_db: float = -22.0
## Duree du fondu enchaine quand la musique change, en secondes.
@export var music_fade: float = 3.0
## Duree minimale de l'ecran de chargement au lancement, en secondes.
@export var loading_time: float = 3.5

## Musiques (res://assets/audio/sfx/), une piste au hasard dans la liste du moment.
## Menu et salle d'attente, recherche (experts et larpeur a part), presentations.
const MENU_MUSIC: PackedStringArray = ["menu_music"]
const TALK_MUSIC: PackedStringArray = ["talk_music"]
const SEARCH_MUSIC: PackedStringArray = ["search_music_1", "search_music_2", "search_music_3"]
const LARPER_MUSIC: PackedStringArray = ["larper_music_1", "larper_music_2", "larper_music_3"]

var _cursor_color := Color.TRANSPARENT  ## couleur des curseurs en place
var _cursor_hidden := false  ## la manette a son propre curseur
var _screens: Dictionary[String, PackedScene] = {}  ## ecrans deja charges, par chemin
var _current_scene := ""
var _switching := false
var _music := ""  ## piste en cours, "" si aucune
var _last_tick := 0  ## derniere seconde sonnee (TICK_FROM)

## Phases dont les dernieres secondes sonnent, et a partir de combien (au plus le tiers de la phase).
const TICK_PHASES: Array[Game.Phase] = [Game.Phase.WRITE, Game.Phase.ANSWERS, Game.Phase.RESEARCH,
	Game.Phase.TALK, Game.Phase.JUDGE, Game.Phase.DEBATE, Game.Phase.VOTE]
const TICK_FROM := 10

@onready var _screen: Node = %Screen
@onready var _fade: ColorRect = %Fade
@onready var _toast: PanelContainer = %Toast
@onready var _toast_label: Label = %ToastLabel
@onready var _loading: ColorRect = %Loading


func _ready() -> void:
	_update_cursors()
	Net.players_changed.connect(_update_cursors)
	Profile.bindings_changed.connect(_update_cursors)  # manette prise ou posee
	Profile.changed.connect(_update_cursors)
	_toast.visible = false
	_fade.color.a = 0.0
	Net.session_started.connect(_refresh_screen)
	Net.session_ended.connect(_on_session_ended)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh_screen())
	_update_music()
	_preload()


## Dernieres secondes de chaque phase, quel que soit l'ecran affiche. Plus bas quand on se parle.
## Chrono arrete (question, buzzers) : la seconde ne change pas, rien ne sonne.
func _process(_delta: float) -> void:
	var second := ceili(Game.time_left)
	if not Net.is_active() or Game.phase not in TICK_PHASES or second > mini(TICK_FROM, int(Game.phase_duration / 3.0)):
		_last_tick = 0
		return
	if second > 0 and second != _last_tick:
		_last_tick = second
		Sfx.play("countdown_final", -16.0 if Game.phase in [Game.Phase.TALK, Game.Phase.DEBATE] else -8.0)


## Ecran de chargement au lancement : les ecrans du jeu se chargent en arriere-plan, l'un apres
## l'autre, puis celui du moment s'affiche dessous. Les spectateurs (Avatar assis fige, atlas des emojis)
## et les emotes globales se preparent ici plutot qu'au premier passage dans la salle.
func _preload() -> void:
	var start := Time.get_ticks_msec()
	for path: String in [menu_scene, cdi_scene, stage_scene]:
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		_screens[path] = ResourceLoader.load_threaded_get(path)
	_show(_wanted_scene(), false)  # deja en partie si on a rejoint pendant le chargement (--join)
	Twitch.preload_emotes()  # pas attendu : les images continuent d'arriver apres l'ecran
	var crowd := ChatterCrowd.new()
	add_child(crowd)
	await crowd.setup([])  # ne remplit que le cache partage (static) de ChatterCrowd
	crowd.queue_free()
	var hold := 0.0 if Args.has("bot") else loading_time
	var left := hold - (Time.get_ticks_msec() - start) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left).timeout
	await create_tween().tween_property(_loading, "modulate:a", 0.0, fade_time).finished
	_loading.queue_free()  # le spinner redessine a chaque image : on ne le garde pas cache


func _exit_tree() -> void:
	# Les curseurs gardent leurs images : on les rend avant l'arret du moteur de rendu,
	# sinon chaque image declenche une erreur a la fermeture.
	if cursor_theme != null:
		cursor_theme.clear()


## La couleur portee dans la partie, sinon celle choisie dans le profil, sinon le bleu des SVG.
## Reglage "System cursor" (Profile.system_cursor) : le curseur du systeme, sans theme.
func _update_cursors() -> void:
	if cursor_theme == null:
		return
	if Gamepad.active != _cursor_hidden:
		_cursor_hidden = Gamepad.active
		_cursor_color = Color.TRANSPARENT
		if _cursor_hidden:
			cursor_theme.hide()
		else:
			cursor_theme.clear()
	if _cursor_hidden:
		return
	if Profile.system_cursor:
		if _cursor_color != Color.TRANSPARENT:
			_cursor_color = Color.TRANSPARENT
			cursor_theme.clear()
		return
	var color := CursorTheme.BLUE
	if Net.players.has(Net.local_id()):
		color = Net.player_color(Net.local_id())
	elif Profile.color.a > 0.0:
		color = Profile.color
	if color != _cursor_color:  # players_changed part aussi pour les chapeaux, les arrivees...
		_cursor_color = color
		cursor_theme.apply(color)


func _wanted_scene() -> String:
	if not Net.is_active():
		return menu_scene
	# Mode complice : toute la manche sur la scene TEDx, en cercle (jamais la salle des PC).
	if Game.accomplice_round and Game.phase in [Game.Phase.WRITE, Game.Phase.INTRO]:
		return stage_scene
	match Game.phase:
		Game.Phase.LOBBY, Game.Phase.WRITE, Game.Phase.INTRO, Game.Phase.RESEARCH:
			return cdi_scene
		_:
			return stage_scene


func _refresh_screen() -> void:
	_update_music()
	var wanted := _wanted_scene()
	if wanted != _current_scene and not _current_scene.is_empty():  # vide : _preload affichera le bon
		_show(wanted, true)


## Ici et pas dans les scenes : la musique doit suivre l'etat du jeu meme d'un ecran a l'autre.
func _update_music() -> void:
	var tracks := PackedStringArray()
	if not Net.is_active() or Game.phase == Game.Phase.LOBBY:
		tracks = MENU_MUSIC
	elif Game.phase == Game.Phase.WRITE:
		tracks = SEARCH_MUSIC  # la manche commence : role pas encore connu, le larpeur bascule a l'INTRO
	elif Game.phase in [Game.Phase.INTRO, Game.Phase.RESEARCH, Game.Phase.ANSWERS]:
		# Le role est connu des l'annonce : sa musique arrive avec lui et continue en recherche.
		tracks = LARPER_MUSIC if Game.is_larper else SEARCH_MUSIC
	elif Game.phase in [Game.Phase.TALK_INTRO, Game.Phase.TALK, Game.Phase.JUDGE]:
		tracks = TALK_MUSIC
	if _music in tracks:
		return  # la piste en cours convient : elle continue sans couper (menu -> lobby)
	Sfx.stop_loop(_music, music_fade)
	_music = "" if tracks.is_empty() else tracks[randi() % tracks.size()]
	if not _music.is_empty():
		Sfx.play_loop(_music, talk_music_db if tracks == TALK_MUSIC else music_db, music_fade, Sfx.MUSIC_BUS)


func _on_session_ended(reason: String) -> void:
	_update_cursors()
	_refresh_screen()
	if not reason.is_empty():
		show_toast(reason)


func _show(scene: String, with_fade: bool) -> void:
	_current_scene = scene
	if _switching:
		return  # le fondu en cours chargera la scene la plus recente
	_switching = true
	if with_fade:
		Sfx.play("phase_whoosh", -8.0)
		await create_tween().tween_property(_fade, "color:a", 1.0, fade_time).finished
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var loaded := ""
	while loaded != _current_scene:
		loaded = _current_scene
		for child in _screen.get_children():
			_screen.remove_child(child)
			child.queue_free()
		_screen.add_child(_screens[loaded].instantiate())
		await get_tree().process_frame
	if with_fade:
		await create_tween().tween_property(_fade, "color:a", 0.0, fade_time).finished
	_switching = false


## Petit message en bas de l'ecran (erreur reseau, joueur parti...).
func show_toast(text: String, duration: float = 4.0) -> void:
	_toast_label.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	Sfx.play("ui_error", -6.0)
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(_toast.hide)
