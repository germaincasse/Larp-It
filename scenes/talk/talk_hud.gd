extends Control
## Affichage tete haute pendant un expose.
##   - l'orateur a son sujet, son chrono, ses feutres et le rappel de ses touches ;
##   - le public voit la scene habillee comme un direct (StreamOverlay) ;
##   - tout le monde peut sortir son telephone (Phone) pour relire ses notes.

## Secondes restantes a partir desquelles le chrono passe au rouge.
@export var panic_seconds: int = 10
## Taille de la pastille du feutre choisi, et des autres, en pixels.
@export var marker_size_selected: float = 40.0
@export var marker_size_idle: float = 26.0

@onready var _speaker_hud: Control = %SpeakerHud
@onready var _overlay: StreamOverlay = %StreamOverlay
@onready var _subject: Label = %HudSubject
@onready var _timer: Label = %HudTimer
@onready var _markers: HBoxContainer = %Markers

var _last_beep_second := -1


func _ready() -> void:
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh())
	var discs := _markers.get_children()
	for i in discs.size():
		(discs[i] as ColorRect).color = Whiteboard.MARKER_COLORS[i]
	_refresh()


func _process(_delta: float) -> void:
	if Game.phase != Game.Phase.TALK:
		return
	var seconds := ceili(Game.time_left)
	_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_timer.modulate = Color(1.0, 0.4, 0.38) if seconds <= panic_seconds else Color.WHITE
	if seconds <= 5 and seconds > 0 and seconds != _last_beep_second:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -10.0)


func _refresh() -> void:
	var speaking := Game.is_local_speaker()
	_speaker_hud.visible = speaking
	_overlay.visible = not speaking
	_subject.text = Game.speaker_subject
	_last_beep_second = -1
	set_marker_color(0)


## Met en avant le feutre choisi (appele par la scene de conference).
func set_marker_color(index: int) -> void:
	var discs := _markers.get_children()
	for i in discs.size():
		var disc := discs[i] as ColorRect
		var side := marker_size_selected if i == index else marker_size_idle
		disc.custom_minimum_size = Vector2(side, side)
		disc.modulate.a = 1.0 if i == index else 0.55
