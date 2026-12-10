class_name VoteRow
extends PanelContainer
## Une ligne du vote : un expose, ses boutons de classement (1er a 6e, selon le nombre de
## joueurs) et le bouton d'accusation, qui vaut la derniere place. Un seul bouton enfonce a la fois.

signal rank_pressed(player_id: int, rank: int)
signal suspect_pressed(player_id: int)

var player_id := 0

@onready var _swatch: ColorRect = %Swatch
@onready var _name: Label = %Name
@onready var _subject: Label = %Subject
@onready var _rank_buttons: Array[Button] = [%Rank1 as Button, %Rank2 as Button, %Rank3 as Button,
		%Rank4 as Button, %Rank5 as Button, %Rank6 as Button]
@onready var _suspect: Button = %Suspect


func _ready() -> void:
	for rank in _rank_buttons.size():
		_rank_buttons[rank].pressed.connect(func() -> void: rank_pressed.emit(player_id, rank))
	_suspect.pressed.connect(func() -> void: suspect_pressed.emit(player_id))


## `picks` : nombre de places de classement (0 a 6), les boutons en trop sont caches.
func setup(id: int, subject: String, picks: int) -> void:
	player_id = id
	_swatch.color = Net.player_color(id)
	_name.text = Net.player_name(id)
	_subject.text = subject
	_subject.visible = not subject.is_empty()  # mode complice : pas de sujet, ligne plus courte
	for rank in _rank_buttons.size():
		_rank_buttons[rank].visible = rank < picks
	show_choice(-1, false)
	set_locked(false)
	visible = true


## Reflete le choix courant : `rank` 0 ou 1, ou -1 si cet expose n'est pas classe.
func show_choice(rank: int, is_suspect: bool) -> void:
	for i in _rank_buttons.size():
		_rank_buttons[i].set_pressed_no_signal(i == rank)
	_suspect.set_pressed_no_signal(is_suspect)


## Le bouton d'accusation (cache pour le larpeur, qui ne designe personne).
func set_suspect_visible(on: bool) -> void:
	_suspect.visible = on
	%Gap.visible = on


## "Larper?", ou "Accomplice?" pour le larpeur du mode complice.
func set_suspect_text(text: String) -> void:
	_suspect.text = text


func set_locked(locked: bool) -> void:
	for button in _rank_buttons:
		button.disabled = locked
	_suspect.disabled = locked
