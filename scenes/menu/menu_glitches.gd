class_name MenuGlitches
extends Control
## Petits hacks du menu principal, de temps en temps, repris des hacks du jeu. Chacun
## s'annonce par un glitch (l'image se dechire un instant), ne dure que quelques secondes et
## disparait au premier clic dessus. Aucun son, sauf au clic du joueur (fenetre fermee, chat
## eclate) : le jeu laisse en fond ne fait pas de bruit.
##   TEAR      l'image se dechire, seule ;
##   CATS      chats qui tournent et rebondissent (Maxwell), qui se dedoublent ;
##   ADS       fausses pubs (Popups) ;
##   WIZZ      fenetre Wizz, et le menu tremble ;
##   ERRORS    boites d'erreur en cascade ;
##   DOWNLOAD  telechargement qui avance par a-coups et reste coince a 99 % ;
##   GRAVITY   tout le menu tombe en tas, puis remonte ;
##   LANGUAGE  le menu passe par plusieurs langues avant de revenir a celle du joueur ;
##   MODEM     la scene 3D se redessine par bandes, comme une image sur un modem 56K.
## Pour garder les boutons utilisables : le calque laisse passer la souris, les fenetres
## s'ouvrent dans le vide autour du personnage, un clic n'importe ou arrete la gravite, la
## langue et le modem. Pas d'effet automatique pendant qu'une fenetre du menu est ouverte.
## Ctrl+H dans le menu (hors release) : play_next.

## La langue affichee vient de changer (LANGUAGE) : le menu refait ses textes formates.
signal locale_flipped

enum Effect { TEAR, CATS, ADS, WIZZ, ERRORS, DOWNLOAD, GRAVITY, LANGUAGE, MODEM }

## Attente avant le premier effet, puis entre deux effets (bornes du tirage, en secondes).
@export var first_delay := Vector2(15.0, 35.0)
@export var interval := Vector2(30.0, 70.0)
## Une fenetre du menu est ouverte a l'echeance : nouvel essai apres ce delai (s).
@export var busy_retry: float = 5.0

@export_group("Dechirure")
## Effet TEAR : nombre de sursauts. Annonce des autres effets : ANNOUNCE_BURSTS.
@export var tear_bursts := Vector2i(2, 4)
## Duree d'un sursaut et pause entre deux (s).
@export var tear_burst_time := Vector2(0.05, 0.16)
@export var tear_gap := Vector2(0.06, 0.3)

@export_group("Fenetres")
## Zone libre ou s'ouvrent les fenetres : entre la carte de profil et la fenetre de jeu,
## sous le logo (ecran de 1920 x 1080). Une fenetre trop large est reduite (pas sous 75 %).
@export var window_area := Rect2(660, 300, 520, 560)
## Temps avant qu'une fenetre se referme seule (s).
@export var window_time: float = 5.0
@export var ad_scene: PackedScene
@export var ad_count := Vector2i(1, 3)
@export var wizz_scene: PackedScene
@export var error_scene: PackedScene
@export var error_count := Vector2i(2, 4)
## Decalage de chaque boite d'erreur sur la precedente (px).
@export var error_step := Vector2(28.0, 24.0)
## Texte des boites d'erreur (cle de traduction, un mot).
@export var error_headline: String = "Crash"
@export var download_scene: PackedScene
## Temps pour atteindre 99 % (s) ; la barre y reste coincee.
@export var download_time: float = 3.5
## Temps restants absurdes (cles de locale/hacks.csv, comme le hack Telechargement).
@export var eta_texts: PackedStringArray = PackedStringArray([
	"4 s", "37 years", "2 days", "-3 min", "12 h", "999 years", "0.5 s", "1 year",
])

@export_group("Chats")
@export var cat_scene: PackedScene
@export var cat_scale: float = 0.6
## Temps a l'ecran (s), vitesse (px/s), tours par seconde.
@export var cat_time: float = 6.0
@export var cat_speed: float = 320.0
@export var cat_spin: float = 0.8
## Probabilite qu'un rebond fasse un chat de plus, jusqu'a max_cats.
@export_range(0.0, 1.0) var cat_split_chance: float = 0.35
@export var max_cats: int = 4

@export_group("Wizz")
@export var wizz_shakes: int = 3
@export var wizz_shake_time: float = 0.3
@export var wizz_pause: float = 0.15
## Deplacement (px) et inclinaison (degres) maximaux du menu qui tremble.
@export var wizz_strength: float = 26.0
@export var wizz_tilt_degrees: float = 1.0

@export_group("Gravite")
## Duree de la chute, temps au sol, duree de la remontee (s).
@export var gravity_fall_time: float = 0.8
@export var gravity_hold: float = 1.4
@export var gravity_rise_time: float = 0.45
## Inclinaison maximale (degres) des morceaux tombes.
@export var gravity_tilt_degrees: float = 12.0

@export_group("Langue")
## Nombre de langues traversees, et temps passe dans chacune (s).
@export var language_steps: int = 5
@export var language_step_time: float = 0.45

@export_group("Modem")
@export var modem_shader: Shader
## Duree du redessin et nombre de bandes.
@export var modem_time: float = 2.6
@export var modem_bands: int = 12

const AdPopup := preload("res://scenes/hacks/popup_storm/ad_popup.gd")
## Les pubs sont lues dans la scene du hack (une seule liste a tenir).
const POPUP_STORM := preload("res://scenes/hacks/popup_storm/popup_storm.tscn")
## Annonce de chaque effet : sursauts de la dechirure, et delai avant l'effet (s).
const ANNOUNCE_BURSTS := Vector2i(1, 2)
const ANNOUNCE_DELAY := 0.12
## Delai entre deux fenetres d'une meme rafale (s).
const WINDOW_STAGGER := 0.14

var _next := 0.0
var _tested := 0
var _ads: Array[HackAdContent] = []
var _tear_tween: Tween
## Fenetres ouvertes par un effet (toutes se ferment au clic).
var _windows: Array[OsWindow] = []
## Chats a l'ecran et leur vitesse (meme ordre), temps avant leur depart.
var _cats: Array[Control] = []
var _cat_velocities: Array[Vector2] = []
var _cats_left := 0.0
## Wizz : temps restant de la secousse en cours.
var _shake_left := 0.0
## Telechargement en cours : sa fenetre et son age (s).
var _download: OsWindow
var _download_age := 0.0
var _eta_left := 0.0
## Gravite : morceaux du menu tombes, et le tween de la chute.
var _fallen: Array[Control] = []
var _gravity_tween: Tween
var _language_tween: Tween
var _modem_tween: Tween

@onready var _menu: Control = get_parent() as Control
@onready var _tear: ColorRect = %Tear
@onready var _cats_root: Control = %Cats
@onready var _windows_root: Control = %Windows


func _ready() -> void:
	_next = randf_range(first_delay.x, first_delay.y)
	var state := POPUP_STORM.get_state()
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == &"ads":
			for ad: HackAdContent in state.get_node_property_value(0, i):
				_ads.append(ad)


## Le menu se ferme (partie lancee) : rien de ce qui depasse du calque ne doit rester, la
## langue surtout, reglee pour tout le jeu.
func _exit_tree() -> void:
	if _language_tween != null:
		_end_language()


func _process(delta: float) -> void:
	_move_cats(delta)
	_shake_menu(delta)
	_update_download(delta)
	_next -= delta
	if _next > 0.0:
		return
	if _busy():
		_next = busy_retry
		return
	_next = randf_range(interval.x, interval.y)
	_play(randi() % Effect.size())


## Un clic sur un chat ou une fenetre la fait disparaitre (et ne va pas plus loin) ; un clic
## n'importe ou arrete la gravite, la langue et le modem.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var at := click.position
	for i in range(_windows.size() - 1, -1, -1):
		if _windows[i].get_global_rect().has_point(at):
			Sfx.play("window_close", -6.0)  # les effets du menu sont muets : seul le clic du joueur sonne
			_dismiss_window(_windows[i])
			get_viewport().set_input_as_handled()
			return
	for i in range(_cats.size() - 1, -1, -1):
		if _cat_center(_cats[i]).distance_to(at) < _cat_reach(_cats[i]) * 0.8:
			Sfx.play("clicker_pop", -6.0)
			_pop_cat(i)
			get_viewport().set_input_as_handled()
			return
	if _language_tween != null:
		_end_language()
	if _modem_tween != null:
		_end_modem()
	if _gravity_tween != null:
		# Les morceaux tombes ne sont pas ou on les voit : ce clic ne fait que tout remettre.
		_end_gravity()
		get_viewport().set_input_as_handled()


## Raccourci de test (Ctrl+H du menu, hors release) : l'effet suivant, tout de suite, a
## tour de role pour les voir tous.
func play_next() -> void:
	_play(_tested % Effect.size())
	_tested += 1


## Un effet tourne deja, ou une fenetre du menu est ouverte.
func _busy() -> bool:
	if _tear.visible or not _cats.is_empty() or not _windows.is_empty() or _shake_left > 0.0 \
			or _gravity_tween != null or _language_tween != null or _modem_tween != null:
		return true
	for sibling: Node in _menu.get_children():
		if sibling != self and (sibling is OsWindow or sibling is SettingsWindow) and (sibling as Control).visible:
			return true
	return false


## Le glitch d'annonce, puis l'effet.
func _play(effect: Effect) -> void:
	if effect == Effect.TEAR:
		_tear_screen(tear_bursts)
		return
	_tear_screen(ANNOUNCE_BURSTS)
	get_tree().create_timer(ANNOUNCE_DELAY).timeout.connect(_start.bind(effect))


func _start(effect: Effect) -> void:
	match effect:
		Effect.CATS:
			_send_cats()
		Effect.ADS:
			_open_ads()
		Effect.WIZZ:
			_wizz()
		Effect.ERRORS:
			_open_errors()
		Effect.DOWNLOAD:
			_open_download()
		Effect.GRAVITY:
			_drop_menu()
		Effect.LANGUAGE:
			_cycle_languages()
		Effect.MODEM:
			_redraw_like_a_modem()


# -----------------------------------------------------------------------------
# Dechirure
# -----------------------------------------------------------------------------

func _tear_screen(bursts: Vector2i) -> void:
	var material := _tear.material as ShaderMaterial
	if _tear_tween != null:
		_tear_tween.kill()
	_tear_tween = create_tween()
	for i in randi_range(bursts.x, bursts.y):
		_tear_tween.tween_callback(func() -> void:
			material.set_shader_parameter(&"seed", randf() * 100.0)
			material.set_shader_parameter(&"strength", randf_range(0.45, 1.0))
			_tear.show())
		_tear_tween.tween_interval(randf_range(tear_burst_time.x, tear_burst_time.y))
		_tear_tween.tween_callback(_tear.hide)
		_tear_tween.tween_interval(randf_range(tear_gap.x, tear_gap.y))


# -----------------------------------------------------------------------------
# Fenetres (pubs, Wizz, erreurs, telechargement)
# -----------------------------------------------------------------------------

## Ouvre une fenetre du hack dans la zone libre (ou a `place`, coin haut gauche), avec son
## "popup". Elle se referme seule apres window_time, ou au premier clic dessus.
func _open_window(scene: PackedScene, place := Vector2.INF) -> OsWindow:
	var window := scene.instantiate() as OsWindow
	# Taille de la scene (ses marges). A l'entree dans l'arbre, un texte a retour a la ligne
	# encore sans largeur s'y compte tres haut et agrandit la fenetre : remise a sa taille
	# a l'image suivante, une fois la mise en page faite.
	var full := Vector2(window.offset_right - window.offset_left, window.offset_bottom - window.offset_top)
	_windows_root.add_child(window)
	window.size = full
	get_tree().process_frame.connect(func() -> void:
		if is_instance_valid(window):
			window.size = full, CONNECT_ONE_SHOT)
	var fit := clampf(window_area.size.x / full.x, 0.75, 1.0)
	var shown := full * fit
	if place == Vector2.INF:
		var room := (window_area.size - shown).max(Vector2.ZERO)
		place = window_area.position + Vector2(randf() * room.x, randf() * room.y)
	place = place.clamp(Vector2.ZERO, (size - shown).max(Vector2.ZERO)).round()
	# Echelle autour du centre (apparition) : la position compense pour que le coin visible
	# tombe sur `place`.
	window.pivot_offset = full / 2.0
	window.position = place - full * (1.0 - fit) / 2.0
	window.scale = Vector2.ONE * fit * 0.85
	window.modulate.a = 0.0
	window.show()
	_windows.append(window)
	var tween := window.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(window, "scale", Vector2.ONE * fit, 0.15)
	tween.tween_property(window, "modulate:a", 1.0, 0.1)
	var id := window.get_instance_id()
	get_tree().create_timer(window_time).timeout.connect(func() -> void: _dismiss_window(instance_from_id(id)))
	return window


## Sans le son de fermeture des fenetres : elle s'efface. Deja fermee par un clic (liberee),
## rien a faire (le minuteur passe instance_from_id, null une fois liberee).
func _dismiss_window(target: Object) -> void:
	if not is_instance_valid(target) or not target in _windows:
		return
	var window := target as OsWindow
	_windows.erase(window)
	if window == _download:
		_download = null
	var tween := window.create_tween().set_parallel()
	tween.tween_property(window, "modulate:a", 0.0, 0.15)
	tween.tween_property(window, "scale", window.scale * 0.9, 0.15)
	tween.chain().tween_callback(window.queue_free)


func _open_ads() -> void:
	if _ads.is_empty():
		return
	var count := randi_range(ad_count.x, ad_count.y)
	for i in count:
		get_tree().create_timer(WINDOW_STAGGER * i).timeout.connect(func() -> void:
			var ad := _open_window(ad_scene) as AdPopup
			ad.show_ad(_ads.pick_random()))


func _open_errors() -> void:
	var count := randi_range(error_count.x, error_count.y)
	var start := window_area.position + Vector2(randf() * 60.0, randf() * 60.0)
	for i in count:
		get_tree().create_timer(WINDOW_STAGGER * i).timeout.connect(func() -> void:
			var dialog := _open_window(error_scene, start + error_step * i)
			(dialog.find_child("Headline") as Label).text = error_headline)


func _open_download() -> void:
	_download = _open_window(download_scene)
	_download_age = 0.0
	_eta_left = 0.0
	_set_download_percent(0.0)


## La barre avance par a-coups jusqu'a 99 % et y reste ; le temps restant n'a aucun sens.
func _update_download(delta: float) -> void:
	if _download == null:
		return
	_download_age += delta
	var target := minf(99.0, floorf(_download_age / download_time * 99.0 / 7.0) * 7.0 + randf() * 3.0)
	_set_download_percent(maxf(target, (_download.get_node("%Bar") as ProgressBar).value))
	_eta_left -= delta
	if _eta_left <= 0.0:
		_eta_left = 0.6
		(_download.get_node("%Eta") as Label).text = tr("Left: %s") % tr(eta_texts[randi() % eta_texts.size()])
	(_download.get_node("%TransferIcon") as Control).offset_transform_rotation = sin(_download_age * 9.0) * 0.12


func _set_download_percent(value: float) -> void:
	value = minf(value, 99.0)
	(_download.get_node("%Bar") as ProgressBar).value = value
	(_download.get_node("%Percent") as Label).text = "%d %%" % int(value)
	(_download.get_node("%Speed") as Label).text = tr("%d / 1,250 MB") % int(value / 100.0 * 1250.0)


## Wizz : la fenetre du larpeur, et tout le menu tremble (sans le son du Wizz).
func _wizz() -> void:
	_open_window(wizz_scene)
	_menu.offset_transform_enabled = true
	var tween := create_tween()
	for i in wizz_shakes:
		tween.tween_callback(func() -> void: _shake_left = wizz_shake_time)
		tween.tween_interval(wizz_shake_time + wizz_pause)


## La secousse est plus forte au debut et s'amortit.
func _shake_menu(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left -= delta
	if _shake_left <= 0.0:
		_menu.offset_transform_position = Vector2.ZERO
		_menu.offset_transform_rotation = 0.0
		return
	var power := _shake_left / wizz_shake_time
	_menu.offset_transform_position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * wizz_strength * power
	_menu.offset_transform_rotation = deg_to_rad(randf_range(-1.0, 1.0) * wizz_tilt_degrees * power)


# -----------------------------------------------------------------------------
# Chats
# -----------------------------------------------------------------------------

func _send_cats() -> void:
	var cat := _spawn_cat(Vector2.ZERO, Vector2.from_angle(randf_range(0.35, 1.2) + PI / 2.0 * randi_range(0, 3)) * cat_speed)
	var reach := _cat_reach(cat)
	_set_cat_center(cat, Vector2(randf_range(reach, size.x - reach), randf_range(reach, size.y - reach)))
	_cats_left = cat_time


func _spawn_cat(center: Vector2, velocity: Vector2) -> Control:
	var cat := cat_scene.instantiate() as Control
	_cats_root.add_child(cat)
	cat.scale = Vector2.ONE * cat_scale
	cat.pivot_offset = cat.size / 2.0
	cat.rotation = randf() * TAU
	_set_cat_center(cat, center)
	cat.modulate.a = 0.0
	cat.create_tween().tween_property(cat, "modulate:a", 1.0, 0.25)
	_cats.append(cat)
	_cat_velocities.append(velocity)
	return cat


## Rebondit sur les bords comme le logo d'un lecteur DVD ; certains rebonds font un chat de
## plus. Au bout de cat_time, ils s'effacent tous.
func _move_cats(delta: float) -> void:
	if _cats.is_empty():
		return
	var count := _cats.size()
	for i in count:
		var cat := _cats[i]
		var reach := _cat_reach(cat)
		var center := _cat_center(cat) + _cat_velocities[i] * delta
		var bounced := false
		if center.x < reach or center.x > size.x - reach:
			_cat_velocities[i].x = -_cat_velocities[i].x
			bounced = true
		if center.y < reach or center.y > size.y - reach:
			_cat_velocities[i].y = -_cat_velocities[i].y
			bounced = true
		_set_cat_center(cat, center.clamp(Vector2(reach, reach), size - Vector2(reach, reach)))
		cat.rotation += cat_spin * TAU * delta
		if bounced and _cats.size() < max_cats and randf() < cat_split_chance:
			_spawn_cat(_cat_center(cat), _cat_velocities[i].rotated(randf_range(0.6, 1.2) * signf(randf() - 0.5)))
	_cats_left -= delta
	if _cats_left <= 0.0:
		for i in range(_cats.size() - 1, -1, -1):
			_pop_cat(i)


## Le chat rapetisse et disparait (clic dessus, ou fin de l'effet).
func _pop_cat(index: int) -> void:
	var cat := _cats[index]
	_cats.remove_at(index)
	_cat_velocities.remove_at(index)
	var tween := cat.create_tween().set_parallel()
	tween.tween_property(cat, "scale", Vector2.ZERO, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(cat, "modulate:a", 0.0, 0.18)
	tween.chain().tween_callback(cat.queue_free)


func _cat_center(cat: Control) -> Vector2:
	return cat.position + cat.pivot_offset


func _set_cat_center(cat: Control, center: Vector2) -> void:
	cat.position = center - cat.pivot_offset


## Demi-diagonale du chat a l'echelle : il ne sort pas de l'ecran, meme de biais.
func _cat_reach(cat: Control) -> float:
	return (cat.size * cat_scale).length() / 2.0


# -----------------------------------------------------------------------------
# Gravite
# -----------------------------------------------------------------------------

## Les morceaux du menu (barre, logo, cartes, fenetre de jeu, dock) tombent en bas de
## l'ecran et s'entassent de travers, puis remontent. Transformation visuelle seulement.
func _drop_menu() -> void:
	_fallen.clear()
	for sibling: Node in _menu.get_children():
		var piece := sibling as Control
		if piece == null or piece == self or not piece.visible or piece is SubViewportContainer \
				or piece is OsWindow or piece is SettingsWindow:
			continue
		_fallen.append(piece)
	_gravity_tween = create_tween().set_parallel()
	for piece in _fallen:
		piece.offset_transform_enabled = true
		piece.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
		var rect := piece.get_global_rect()
		var drop := maxf(size.y - rect.end.y - randf() * minf(rect.size.y, 140.0), 0.0)
		var delay := randf() * 0.25
		_gravity_tween.tween_property(piece, "offset_transform_position:y", drop, gravity_fall_time) \
				.set_delay(delay).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_gravity_tween.tween_property(piece, "offset_transform_rotation",
				deg_to_rad(randf_range(-1.0, 1.0) * gravity_tilt_degrees), gravity_fall_time).set_delay(delay)
	_gravity_tween.chain().tween_interval(gravity_hold)
	_gravity_tween.chain().tween_callback(_end_gravity)


## Tout remonte a sa place (fin de l'effet, ou clic).
func _end_gravity() -> void:
	if _gravity_tween != null:
		_gravity_tween.kill()
		_gravity_tween = null
	var rise := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for piece in _fallen:
		if is_instance_valid(piece):
			rise.tween_property(piece, "offset_transform_position", Vector2.ZERO, gravity_rise_time)
			rise.tween_property(piece, "offset_transform_rotation", 0.0, gravity_rise_time)
	var pieces := _fallen.duplicate()
	_fallen.clear()
	rise.chain().tween_callback(func() -> void:
		for piece: Control in pieces:
			if is_instance_valid(piece):
				piece.offset_transform_enabled = false)


# -----------------------------------------------------------------------------
# Langue
# -----------------------------------------------------------------------------

## Plusieurs langues du jeu tirees au hasard, puis retour a celle du joueur (Profile).
func _cycle_languages() -> void:
	var others := Array(Profile.LANGUAGES).filter(func(code: String) -> bool: return code != Profile.language)
	others.shuffle()
	_language_tween = create_tween()
	for code: String in others.slice(0, language_steps):
		_language_tween.tween_callback(func() -> void:
			TranslationServer.set_locale(code)
			locale_flipped.emit())
		_language_tween.tween_interval(language_step_time)
	_language_tween.tween_callback(_end_language)


func _end_language() -> void:
	if _language_tween != null:
		_language_tween.kill()
		_language_tween = null
	TranslationServer.set_locale(Profile.language)
	locale_flipped.emit()


# -----------------------------------------------------------------------------
# Modem 56K
# -----------------------------------------------------------------------------

## La scene 3D du fond (noeud Background du menu) disparait et revient de haut en bas, par
## bandes, avec le shader du hack Modem 56K.
func _redraw_like_a_modem() -> void:
	var background := _menu.get_node_or_null(^"Background") as CanvasItem
	if background == null or modem_shader == null:
		return
	var material := ShaderMaterial.new()
	material.shader = modem_shader
	material.set_shader_parameter(&"reveal", 0.0)
	background.material = material
	_modem_tween = create_tween()
	for band in range(1, modem_bands + 1):
		_modem_tween.tween_interval(modem_time / modem_bands * randf_range(0.4, 1.6))
		_modem_tween.tween_callback(material.set_shader_parameter.bind(&"reveal", float(band) / modem_bands))
	_modem_tween.tween_callback(_end_modem)


func _end_modem() -> void:
	if _modem_tween != null:
		_modem_tween.kill()
		_modem_tween = null
	var background := _menu.get_node_or_null(^"Background") as CanvasItem
	if background != null:
		background.material = null
