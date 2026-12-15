class_name Phone
extends Control
## Telephone du joueur pendant les exposes : il le sort pour relire ses notes.
## Range, seul le haut depasse en bas de l'ecran. La scene qui l'utilise appelle
## toggle() ; le telephone ne lit aucune touche lui-meme.
## Celui du larpeur a en plus des applis de sabotage (PhoneApps) : la souris y passe tant qu'il est
## sorti (StagePhase._phoning).

signal raised_changed(raised: bool)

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

var _tween: Tween
var _apps: PhoneApps  ## (larpeur) null tant que le joueur local ne l'a pas ete

@onready var _body: Control = %Body
@onready var _notes: Label = %PhoneNotes
@onready var _scroll: ScrollContainer = %PhoneScroll
@onready var _clock: Label = %PhoneClock
## Rappel de la touche (touche, icone, "Notes") pose juste au-dessus du telephone range :
## il suit le telephone, et laisse la barre des touches du bas plus courte (elle passait
## sous le haut du telephone chez l'orateur).
@onready var _hint: Control = %Hint
@onready var _notes_header: Control = $Body/Screen/VBox/Header


func _ready() -> void:
	_body.offset_transform_position = Vector2(0.0, lowered_offset)
	_refresh_key()
	Profile.bindings_changed.connect(_refresh_key)
	refresh()


func _refresh_key() -> void:
	($Body/Hint/HBox/Key/Label as Label).text = TalkHud.key_label(&"talk_phone")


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
	_refresh_apps()


## Vrai quand le telephone a des applis ou cliquer (larpeur, pendant un expose).
func has_apps() -> bool:
	return Game.has_phone_powers()


## Revient aux notes (un defi de la roue vient d'arriver).
func show_notes() -> void:
	if _apps != null:
		_apps.open(PhoneApps.App.NOTES)


## Touche 1 a 4, telephone sorti : change d'appli. Faux si elle n'est pas pour lui.
func press_key(slot: int) -> bool:
	if not has_apps() or slot < 0 or slot >= PhoneApps.DOCK.size():
		return false
	_apps.press_key(slot)
	return true


## Le point le plus proche de `at` sur l'ecran du telephone sorti : la souris y reste.
func clamp_cursor(at: Vector2) -> Vector2:
	var area := get_global_rect().grow(-18.0)
	return at.clamp(area.position, area.end)


func _refresh_apps() -> void:
	if has_apps() and _apps == null:
		_apps = PhoneApps.new()
		var column := $Body/Screen/VBox
		column.add_child(_apps)
		column.move_child(_apps, $Body/Screen/VBox/HomeBar.get_index())
		_apps.app_changed.connect(_refresh_apps)
	if _apps != null:
		_apps.visible = has_apps()
		_apps.raised = raised
	var notes_shown := not has_apps() or _apps.app == PhoneApps.App.NOTES
	_notes_header.visible = notes_shown
	_scroll.visible = notes_shown
	($Body/Hint/HBox/Action as Label).text = "Hacks" if has_apps() else "Notes"


func toggle() -> void:
	set_raised(not raised)


## Sort ou range le telephone. `animate` a false le place tout de suite.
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
	_scroll.scroll_vertical += steps * scroll_step
