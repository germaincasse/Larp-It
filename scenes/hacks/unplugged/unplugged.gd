extends HackEffect
## Hack "Unplugged" : pendant `duration` secondes, le PC de la victime n'a plus internet.
## Retour du test avec des joueurs : se lever de son PC doit avoir un prix. Ce hack ne part
## donc que sur un joueur debout (HackDef.requires_standing, verifie par l'hote).
##
## Comme pour le modem 56K, la page deja affichee reste lisible et utilisable : c'est tout ce
## qui doit arriver ensuite qui echoue (Browser.set_offline) : nouvelle page, recherche, lien,
## precedent, suivant, rechargement, et les images de la page qui n'etaient pas encore
## arrivees (elles ne s'affichent jamais, comme une image cassee). A la fin, la connexion
## revient et la page "pas de connexion" affichee se recharge seule.
##
## Le hack n'est pas colle a une page (HackDef.Kind.OVERLAY) : il doit survivre aux
## navigations. Son indicateur "hors ligne" est deplace dans la zone de page du navigateur
## pour suivre la fenetre, sans passer devant les autres fenetres.
##
## Ecran vu par le larpeur : la page hors ligne part comme les autres pages
## (Browser.get_screen_view, ScreenState.PageKind.OFFLINE).

## Duree (secondes) de la coupure.
@export var duration: float = 20.0

var _time_left := 0.0
## Blocs de la page affichee deja la avant la coupure (ou a l'arrivee de la page hors ligne).
var _known: Dictionary = {}

@onready var _overlay: Control = %BrowserOverlay


func _start() -> void:
	_time_left = duration
	_remember_blocks()
	browser.page_changed.connect(_on_page_changed)
	_overlay.reparent(browser.page_hack_layer.get_parent(), false)
	browser.set_offline(true)


func _process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_time_left -= delta
	if _time_left <= 0.0:
		finish()
		return
	_drop_late_images()


func _remember_blocks() -> void:
	_known.clear()
	for block in browser.get_page_blocks():
		_known[block] = true


## Une image de la page qui finit d'arriver apres la coupure n'est jamais arrivee.
func _drop_late_images() -> void:
	for block in browser.get_page_blocks():
		if _known.has(block):
			continue
		var page_block := block as PageBlock
		if page_block != null and page_block.image_rect != null:
			page_block.visible = false
		else:
			_known[block] = true


func _on_page_changed(_url: String) -> void:
	if is_queued_for_deletion():
		return
	_remember_blocks()
	Sfx.play("ui_error", -8.0)


func _cleanup() -> void:
	if is_instance_valid(browser):
		if browser.page_changed.is_connected(_on_page_changed):
			browser.page_changed.disconnect(_on_page_changed)
		if browser.is_queued_for_deletion():
			browser.offline = false
		else:
			browser.set_offline(false)
	# L'indicateur vit dans le navigateur depuis _start : il ne part pas tout seul avec nous.
	if is_instance_valid(_overlay):
		_overlay.queue_free()
