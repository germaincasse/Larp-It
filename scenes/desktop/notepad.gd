extends TextEdit
## Bloc-notes : ce que le joueur ecrit ici est garde dans Game.notes et reaffiche
## sur son pense-bete pendant son expose.

## Mode miroir (console du larpeur, ScreenMirror) : affiche les notes d'un autre joueur,
## sans jamais toucher a Game.notes ni faire de bruit.
@export var remote_view: bool = false

var _syncing := false


func _ready() -> void:
	# Pas de editable = false : le texte passerait en gris. Le miroir ne recoit ni souris
	# ni clavier (voir screen_mirror.tscn).
	context_menu_enabled = false  # pas de Copier / Coller au clic droit (voir _gui_input)
	middle_mouse_paste_enabled = false
	if remote_view:
		return
	text = Game.notes
	text_changed.connect(_on_text_changed)
	# Le bureau reste ouvert du lobby a la recherche : une nouvelle manche (ou partie) vide Game.notes,
	# le bloc-notes doit suivre (playtest du 2026-12-18 : les notes de la partie d'avant restaient).
	Game.brief_changed.connect(_sync)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _sync())


func _sync() -> void:
	if text != Game.notes:
		_syncing = true
		text = Game.notes
		clear_undo_history()
		_syncing = false


func _on_text_changed() -> void:
	if _syncing:
		return
	Game.notes = text
	Sfx.play_random("key_type", 3, -16.0)


## Pas de copier-coller (retour du test du 2026-12-06) : les notes se tapent a la main, on ne
## recopie pas une page entiere. Ni raccourcis (Ctrl+C/X/V, Maj+Inser), ni menu du clic droit.
func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_copy") or event.is_action_pressed(&"ui_cut") \
			or event.is_action_pressed(&"ui_paste"):
		accept_event()


## Ni glisser-deposer d'un texte venu d'ailleurs (playtest du 2026-12-18 : retirer le copier-coller).
## Les pages du navigateur ne se selectionnent plus non plus (blocs de scenes/desktop/browser).
func _can_drop_data(_at_position: Vector2, _data: Variant) -> bool:
	return false
