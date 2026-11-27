extends Control
## Affichage tete haute pendant un expose : orateur, sujet, chrono, viseur.
## L'orateur voit en plus ses notes et ses feutres, le public voit ses reactions possibles.

@onready var _speaker: Label = %HudSpeaker
@onready var _subject: Label = %HudSubject
@onready var _timer: Label = %HudTimer
@onready var _notes_card: Control = %NotesCard
@onready var _notes: Label = %HudNotes
@onready var _markers: HBoxContainer = %Markers
@onready var _speaker_hints: Label = %SpeakerHints
@onready var _audience_hints: Label = %AudienceHints

var _last_beep_second := -1


func _ready() -> void:
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh())
	var squares := _markers.get_children()
	for i in squares.size():
		(squares[i] as ColorRect).color = Whiteboard.MARKER_COLORS[i]
	_refresh()


func _process(_delta: float) -> void:
	if Game.phase != Game.Phase.TALK:
		return
	var seconds := ceili(Game.time_left)
	_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_timer.modulate = Color(1.0, 0.35, 0.3) if seconds <= 10 else Color.WHITE
	if seconds <= 5 and seconds > 0 and seconds != _last_beep_second:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -10.0)


func _refresh() -> void:
	var speaking := Game.is_local_speaker()
	# Le public lit le sujet sur l'ecran geant : seul l'orateur, qui lui tourne le dos, l'a ici.
	_speaker.visible = speaking
	_subject.visible = speaking
	_subject.text = Game.speaker_subject
	_notes_card.visible = speaking
	_notes.text = Game.notes if not Game.notes.strip_edges().is_empty() else tr("(no notes)")
	_markers.visible = speaking
	_speaker_hints.visible = speaking
	_audience_hints.visible = not speaking
	_last_beep_second = -1
	set_marker_color(0)


## Met en avant le feutre choisi (appele par la scene de conference).
func set_marker_color(index: int) -> void:
	var squares := _markers.get_children()
	for i in squares.size():
		var square := squares[i] as ColorRect
		square.modulate.a = 1.0 if i == index else 0.3
		square.custom_minimum_size = Vector2(66, 66) if i == index else Vector2(45, 45)
