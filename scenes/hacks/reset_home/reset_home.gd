extends HackEffect
## Hack "Retour a zero" : le navigateur de la victime "plante". Il revient a la page
## d'accueil en oubliant tout son historique (le bouton Precedent ne sert plus a rien),
## la fenetre du navigateur se ferme et une fausse boite d'erreur apparait.
## Quand la victime clique OK, le navigateur se rouvre, vide, et le hack s'arrete.

const ErrorDialog := preload("res://scenes/hacks/reset_home/error_dialog.gd")

@onready var _dialog: ErrorDialog = %ErrorDialog

var _browser_window: XpWindow


func _start() -> void:
	browser.reset()
	_browser_window = _find_browser_window()
	if _browser_window != null:
		_browser_window.close()
	Sfx.play("ui_error")
	_dialog.open()
	_dialog.acknowledged.connect(_on_acknowledged)


func _on_acknowledged() -> void:
	if _browser_window != null:
		_browser_window.open()
	finish()


func _cleanup() -> void:
	# Si le hack est retire avant le clic sur OK, on ne laisse pas la victime sans navigateur.
	if is_instance_valid(_browser_window) and not _browser_window.visible:
		_browser_window.open()


## La fenetre XP qui contient le navigateur (le premier parent de type XpWindow).
func _find_browser_window() -> XpWindow:
	var node: Node = browser
	while node != null:
		if node is XpWindow:
			return node as XpWindow
		node = node.get_parent()
	return null
