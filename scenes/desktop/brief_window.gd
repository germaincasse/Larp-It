extends OsWindow
## Fenetre "Brief" : rappelle au joueur le theme et son sujet. Rien d'autre.

## Mode miroir (console du larpeur, ScreenMirror) : affiche la consigne d'un autre joueur
## (show_brief), jamais celle du joueur local.
@export var remote_view: bool = false

@onready var _theme_label: Label = %ThemeLabel
@onready var _subject_label: Label = %SubjectLabel


func _ready() -> void:
	super()
	if remote_view:
		show_brief("", "")
		return
	Game.brief_changed.connect(refresh)
	refresh()


func refresh() -> void:
	# Larpeur : il ne decouvre son sujet qu'au debut des exposes.
	show_brief(Game.theme, "???" if Game.is_larper and Game.subject.is_empty() else Game.subject)


func show_brief(theme_name: String, subject_name: String) -> void:
	_theme_label.text = theme_name
	_subject_label.text = subject_name
