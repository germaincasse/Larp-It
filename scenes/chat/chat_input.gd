class_name ChatInput
extends LineEdit
## Champ de saisie du chat textuel (autoload TextChat). La scene qui l'affiche l'ouvre (open)
## sur l'action chat_open ; Entree envoie, Echap annule. Ferme, il est cache et ne prend aucune
## touche : les lettres retournent au jeu.
## Tant qu'il a le clavier, il avale les touches du clavier (deplacements, feutres, menu
## radial) : seules les touches tenues (Input.is_action_pressed) passent encore, a la scene de
## les couper pendant la saisie (TextChat.typing).

## Le champ vient de se fermer (message envoye, Echap, clic ailleurs).
signal closed

var _open := false


func _ready() -> void:
	visible = false
	max_length = TextChat.MAX_LENGTH
	# Un message refuse (trop de messages d'affilee) garde le champ ouvert, en saisie.
	keep_editing_on_text_submit = true
	text_submitted.connect(_on_submitted)
	gui_input.connect(_on_gui_input)
	focus_exited.connect(close)
	# Ecran qui se cache sous le champ (fin de l'expose, changement de phase) : la saisie s'arrete,
	# sinon TextChat.typing resterait vrai et le jeu croirait qu'on ecrit encore.
	visibility_changed.connect(func() -> void:
		if _open and not is_visible_in_tree():
			close())


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	clear()
	grab_focus()
	edit()
	if not has_focus():
		# Colonne du chat encore cachee (aucun message) : la scene l'affiche juste apres l'appel.
		(func() -> void:
			if _open:
				grab_focus()
				edit()).call_deferred()
	TextChat.typing = true


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false  # rend le clavier (focus) au jeu
	clear()
	TextChat.typing = false
	closed.emit()


func _on_submitted(value: String) -> void:
	if TextChat.clean(value).is_empty():
		close()
	elif TextChat.send(value):
		close()
	else:
		Sfx.play("ui_error", -8.0)


## Signal gui_input : recu avant le traitement du LineEdit, et avant le menu Echap
## (_unhandled_input), qui s'ouvrirait sinon par-dessus le champ.
func _on_gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"toggle_mouse"):
		accept_event()
		close()
