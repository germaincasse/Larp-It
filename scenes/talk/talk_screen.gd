extends Control
## Contenu de l'ecran geant de la scene (affiche dans le SubViewport de ted_stage.tscn).
## Pendant un expose : a gauche une colonne avec l'orateur, son sujet, l'image du sujet et
## le chrono ; tout le reste est blanc, pour ecrire. Le tableau blanc couvre tout l'ecran.
## Entre les exposes : un ecran d'attente.

@onready var _speaker: Label = %SpeakerLabel
@onready var _subject: Label = %SubjectLabel
@onready var _timer: Label = %TimerLabel
@onready var _image: TextureRect = %SubjectImage
@onready var _no_image: Label = %NoImageLabel
@onready var _whiteboard: Whiteboard = %Whiteboard
@onready var _pointer: Control = %Pointer
@onready var _idle: Control = %IdleScreen
@onready var _idle_label: Label = %IdleLabel


func _ready() -> void:
	Game.phase_changed.connect(_on_phase_changed)
	Game.pointer_updated.connect(_on_pointer_updated)
	_pointer.visible = false
	_on_phase_changed(Game.phase)


func _process(_delta: float) -> void:
	if Game.phase == Game.Phase.TALK:
		var seconds := ceili(Game.time_left)
		_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
		_timer.modulate = Color(1.0, 0.3, 0.25) if seconds <= 10 else Color.WHITE


func _on_phase_changed(phase: Game.Phase) -> void:
	_pointer.visible = false
	match phase:
		Game.Phase.TALK_INTRO:
			_whiteboard.clear()
			_show_speaker()
			_timer.text = ""
		Game.Phase.TALK:
			_show_speaker()  # aussi ici : l'ecran peut naitre en plein expose (partie de test)
		Game.Phase.VOTE:
			_show_idle("Vote")
		Game.Phase.RESULTS:
			_show_idle("Results")
		Game.Phase.FINAL:
			_show_idle("")
		_:
			_show_idle("")


func _show_speaker() -> void:
	_idle.visible = false
	_speaker.text = "???" if TalkEvents.active(TalkEvents.VPN) else Net.player_name(Game.speaker_id)
	_subject.text = Game.speaker_subject
	_image.texture = Game.speaker_image
	_no_image.visible = Game.speaker_image == null


func _show_idle(text: String) -> void:
	_idle.visible = true
	_idle_label.text = text


func _on_pointer_updated(uv: Vector2, is_visible: bool) -> void:
	_pointer.visible = is_visible and Game.phase == Game.Phase.TALK
	_pointer.position = uv * size - _pointer.size * 0.5
