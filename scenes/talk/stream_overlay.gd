class_name StreamOverlay
extends Control
## Habillage "direct" de la vue des spectateurs pendant un expose : pastille LIVE,
## nombre de spectateurs, chrono, bandeau de l'orateur, colonne de chat et rappel des
## reactions.
##
## Le chat affiche tout ce qui passe par Game.chat_message : aujourd'hui les reactions
## des joueurs, demain les messages d'un chat Twitch. Pour brancher une autre source,
## appeler Game.post_chat(auteur, texte, couleur) : rien a changer ici.

## Scene d'une ligne de chat (res://scenes/talk/chat_message.tscn).
@export var message_scene: PackedScene
## Nombre de messages gardes a l'ecran ; les plus anciens sont retires.
@export var max_messages: int = 14
## Secondes restantes a partir desquelles le chrono passe au rouge.
@export var panic_seconds: int = 10

var _live_tween: Tween

@onready var _live_dot: CanvasItem = %LiveDot
@onready var _viewers: Label = %ViewerCount
@onready var _timer: Label = %StreamTimer
@onready var _disc: ColorRect = %SpeakerDisc
@onready var _name: Label = %SpeakerName
@onready var _subject: Label = %SpeakerSubject
@onready var _messages: VBoxContainer = %Messages


func _ready() -> void:
	Game.chat_message.connect(add_message)
	Game.phase_changed.connect(_on_phase_changed)
	Net.players_changed.connect(refresh)
	visibility_changed.connect(_update_live_blink)
	refresh()
	_update_live_blink()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var seconds := ceili(Game.time_left)
	_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_timer.modulate = Color(1.0, 0.4, 0.38) if seconds <= panic_seconds else Color.WHITE


## Met a jour le bandeau de l'orateur et le nombre de spectateurs.
func refresh() -> void:
	_name.text = Net.player_name(Game.speaker_id)
	_subject.text = Game.speaker_subject
	_disc.color = Net.player_color(Game.speaker_id)
	set_viewers(maxi(Net.players.size() - 1, 0))


## Nombre affiche a cote de l'oeil (joueurs dans le public, plus tard spectateurs Twitch).
func set_viewers(count: int) -> void:
	_viewers.text = str(count)


## Ajoute une ligne en bas du chat.
func add_message(author: String, text: String, color: Color = Color.WHITE) -> void:
	if message_scene == null:
		return
	var line := message_scene.instantiate() as ChatMessage
	_messages.add_child(line)
	line.setup(author, text, color)
	while _messages.get_child_count() > max_messages:
		var oldest := _messages.get_child(0)
		_messages.remove_child(oldest)
		oldest.queue_free()


func clear_chat() -> void:
	for line in _messages.get_children():
		line.queue_free()


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase == Game.Phase.TALK_INTRO:
		clear_chat()
	refresh()


## La pastille LIVE clignote doucement tant que l'habillage est affiche.
func _update_live_blink() -> void:
	if _live_tween != null:
		_live_tween.kill()
		_live_tween = null
	_live_dot.modulate.a = 1.0
	if not is_visible_in_tree():
		return
	_live_tween = create_tween().set_loops()
	_live_tween.tween_property(_live_dot, "modulate:a", 0.25, 0.7)
	_live_tween.tween_property(_live_dot, "modulate:a", 1.0, 0.7)
