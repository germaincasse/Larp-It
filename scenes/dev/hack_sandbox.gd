extends Control
## Banc d'essai des hacks (lancer cette scene seule avec F6).
##
## Affiche le bureau d'un joueur, comme en partie, avec par-dessus un panneau qui liste
## tous les hacks du catalogue (res://data/hack_catalog.tres). Un clic sur un hack
## l'envoie sur ce PC, exactement comme si le larpeur venait de le lancer.
##
## Les hacks "de page" (gravite, langue, modem, casse-briques) s'accrochent a la page
## web affichee : ouvre d'abord une page avec un des boutons du haut.
##   "Page de test" : un faux article, sans internet (a privilegier).
##   "Recherche dahu" : une vraie recherche. Les moteurs bloquent vite les robots,
##                      donc une seule recherche par lancement.

## Bouton d'un hack, instancie une fois par hack du catalogue.
@export var hack_button_scene: PackedScene
## Recherche lancee par le bouton "Recherche".
@export var test_query: String = "dahu"
## Theme et sujet affiches dans Consigne.txt pendant les essais.
@export var test_theme: String = "Mythical creatures"
@export var test_subject: String = "The dahu"

## Adresse du faux article de test (servi depuis le cache du navigateur, sans reseau).
const OFFLINE_URL := "http://www.dahu-du-jura.fr/le-dahu"

var _searched := false

@onready var _desktop: Desktop = %Desktop
@onready var _hack_list: Container = %HackList
@onready var _offline_button: Button = %OfflineButton
@onready var _search_button: Button = %SearchButton
@onready var _first_result_button: Button = %FirstResultButton
@onready var _stop_button: Button = %StopButton
@onready var _status: Label = %SandboxStatus


func _ready() -> void:
	Game.theme = test_theme
	Game.subject = test_subject
	Game.time_left = 180.0
	Game.brief_changed.emit()
	_desktop.start_session()
	_search_button.text = tr("Search: %s") % test_query
	_offline_button.pressed.connect(open_offline_page)
	_search_button.pressed.connect(_on_search_pressed)
	_first_result_button.pressed.connect(_on_first_result_pressed)
	_stop_button.pressed.connect(stop_all_hacks)
	_fill_hack_list()


## Envoie un hack sur ce PC, comme si l'hote l'avait accepte.
func send_hack(hack_id: StringName, hack_seed: int = -1) -> void:
	if hack_seed < 0:
		hack_seed = randi()
	Game.hack_received.emit(hack_id, hack_seed)
	_status.text = tr("Sent: %s") % hack_id


## Affiche un faux article servi sans internet, pour tester les hacks de page.
func open_offline_page() -> void:
	var browser := _desktop.browser
	# Le navigateur n'a pas d'entree publique pour afficher une page locale : on depose
	# la page dans son cache, puis on y navigue comme vers une vraie adresse.
	browser._cache[OFFLINE_URL] = {
		"kind": "article", "title": "Le dahu, un animal bien réel", "host": "www.dahu-du-jura.fr",
		"blocks": _offline_blocks(), "image": "",
		"footer": "Page de test du banc d'essai (aucune connexion internet).",
	}
	browser.navigate(OFFLINE_URL)


## Retire tous les hacks en cours (bureau et page). Les hacks de page reviendront si
## on recharge la page : c'est le comportement normal en partie.
func stop_all_hacks() -> void:
	for effect in _desktop.hack_layer.get_children():
		if effect is HackEffect:
			(effect as HackEffect).finish()
	for effect in _desktop.browser.page_hack_layer.get_children():
		if effect is HackEffect:
			(effect as HackEffect).finish()
	_desktop.browser._page_hacks.clear()
	Sfx.stop_all_loops()
	_status.text = tr("Stopped.")


func _fill_hack_list() -> void:
	for child in _hack_list.get_children():
		child.queue_free()
	for hack in Game.catalog.hacks:
		if hack == null:
			continue
		var button := hack_button_scene.instantiate() as Button
		button.text = tr(hack.display_name)
		button.icon = hack.icon
		var kind := tr("web page") if hack.kind == HackDef.Kind.PAGE else tr("desktop")
		button.tooltip_text = "%s (%s, %d s)" % [tr(hack.description), kind, int(hack.cooldown)]
		var hack_id := hack.id
		button.pressed.connect(func() -> void: send_hack(hack_id))
		_hack_list.add_child(button)
	if _hack_list.get_child_count() == 0:
		_status.text = tr("Empty catalog.")


func _on_search_pressed() -> void:
	if _searched:
		return
	# Une seule vraie recherche par lancement : les moteurs bloquent les robots.
	_searched = true
	_search_button.disabled = true
	_desktop.browser.search(test_query)


func _on_first_result_pressed() -> void:
	var rows := _desktop.browser.get_page_blocks()
	for row in rows:
		if row is SearchResultRow and not (row as SearchResultRow).url.is_empty():
			_desktop.browser.navigate((row as SearchResultRow).url)
			return
	_status.text = tr("No results.")


func _offline_blocks() -> Array:
	return [
		{"type": "p", "text": "Le [b]dahu[/b] est un mammifère des montagnes du Jura et des Alpes. Ses pattes sont plus courtes d'un côté que de l'autre, ce qui lui permet de marcher à flanc de colline sans tomber. Il ne peut tourner autour de la montagne que dans un seul sens."},
		{"type": "h", "level": 2, "text": "Description"},
		{"type": "p", "text": "On distingue le dahu lévogyre, qui tourne dans le sens inverse des aiguilles d'une montre, et le dahu dextrogyre. Les deux espèces ne peuvent pas se croiser sans que l'une des deux fasse demi-tour, ce qui la fait immédiatement rouler en bas de la pente."},
		{"type": "p", "text": "Son pelage est brun clair en été et blanc en hiver. Il mesure environ 60 centimètres au garrot, côté long."},
		{"type": "h", "level": 2, "text": "La chasse au dahu"},
		{"type": "p", "text": "La chasse se pratique la nuit, avec un sac et une lampe. Le chasseur novice tient le sac ouvert au bas d'un talus pendant que les autres rabattent l'animal en sifflant. Il attend souvent très longtemps."},
		{"type": "li", "text": "Se munir d'un grand sac en toile."},
		{"type": "li", "text": "Siffler doucement, le dahu est timide."},
		{"type": "li", "text": "Ne jamais le prendre à rebrousse-poil."},
		{"type": "h", "level": 2, "text": "Dans la culture populaire"},
		{"type": "p", "text": "Le dahu apparaît sur des cartes postales, des étiquettes de fromage et dans de nombreuses colonies de vacances. Un musée du Jura affirme posséder un spécimen empaillé, mais il est toujours en restauration."},
		{"type": "p", "text": "Selon une étude très sérieuse, 87 % des élèves de sixième ont déjà vu un dahu, contre 3 % des administrateurs réseau."},
	]
