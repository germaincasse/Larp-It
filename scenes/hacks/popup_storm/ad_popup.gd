extends OsWindow
## Une fausse pub du hack "Popups" : une fenetre du systeme avec un bandeau criard.
##
## Deux pieges possibles, tires au sort par le hack :
##   esquive   : la fenetre saute ailleurs la premiere fois que la souris approche
##               de sa croix de fermeture ;
##   multiplie : quand on la ferme (ou qu'on clique son bouton), deux autres pubs
##               apparaissent a la place.

## Emis quand la pub doit en ouvrir deux autres en disparaissant.
signal split_requested

## Distance (pixels) autour de la croix a partir de laquelle la fenetre esquive.
@export var dodge_distance: float = 60.0
## Duree (secondes) du saut d'esquive.
@export var dodge_duration: float = 0.12

## Nombre d'esquives restantes (0 = la fenetre se laisse fermer).
var dodges_left := 0
## Vrai si la fermeture de cette pub en ouvre deux autres.
var splits := false
## Tirages de l'esquive (le hack y met son propre generateur).
var rng := RandomNumberGenerator.new()

var _dodge_tween: Tween

@onready var _banner: PanelContainer = %Banner
@onready var _ad_icon: TextureRect = %AdIcon
@onready var _headline: Label = %Headline
@onready var _call_to_action: Button = %CallToAction


func _ready() -> void:
	super()
	_call_to_action.pressed.connect(_on_call_to_action)
	closed.connect(func() -> void:
		if splits:
			split_requested.emit())
	# Le bouton clignote comme une vraie pub de 2004.
	var blink := create_tween().set_loops()
	blink.tween_property(_call_to_action, "modulate", Color(1.0, 1.0, 0.3), 0.25)
	blink.tween_property(_call_to_action, "modulate", Color.WHITE, 0.25)


func show_ad(ad: HackAdContent) -> void:
	title = tr(ad.title)
	_headline.text = tr(ad.headline)
	_call_to_action.text = tr(ad.button_text)
	_ad_icon.texture = ad.icon
	_banner.self_modulate = ad.accent


func _process(_delta: float) -> void:
	# La pub peut avoir ete fermee plus tot dans cette meme image.
	if is_queued_for_deletion():
		return
	if dodges_left <= 0 or not visible:
		return
	var danger := _close_button.get_global_rect().grow(dodge_distance)
	if danger.has_point(get_global_mouse_position()):
		dodges_left -= 1
		_dodge()


## Saute vers un autre endroit du bureau, en restant loin de la souris.
func _dodge() -> void:
	var parent_control := get_parent() as Control
	if parent_control == null:
		return
	var free_space := (parent_control.size - size).max(Vector2.ZERO)
	var mouse := get_global_mouse_position()
	var target := position
	for attempt in 8:
		target = Vector2(free_space.x * rng.randf(), free_space.y * rng.randf())
		if target.distance_to(mouse) > 450.0:
			break
	if _dodge_tween != null:
		_dodge_tween.kill()
	_dodge_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_dodge_tween.tween_property(self, "position", target, dodge_duration)
	Sfx.play("ui_error", -8.0, 1.4)


func _on_call_to_action() -> void:
	# Cliquer sur la pub, c'est toujours une mauvaise idee : elle en ouvre deux autres.
	splits = true
	close()
