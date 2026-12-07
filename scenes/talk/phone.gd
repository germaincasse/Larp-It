class_name Phone
extends Control
## Telephone du joueur pendant les exposes : il le sort pour relire ses notes.
## Range, seul le haut depasse en bas de l'ecran. La scene qui l'utilise appelle
## toggle() ; le telephone ne lit aucune touche lui-meme.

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

@onready var _body: Control = %Body
@onready var _notes: Label = %PhoneNotes
@onready var _scroll: ScrollContainer = %PhoneScroll
@onready var _clock: Label = %PhoneClock
## Rappel de la touche (touche, icone, "Notes") pose juste au-dessus du telephone range :
## il suit le telephone, et laisse la barre des touches du bas plus courte (elle passait
## sous le haut du telephone chez l'orateur).
@onready var _hint: Control = %Hint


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
