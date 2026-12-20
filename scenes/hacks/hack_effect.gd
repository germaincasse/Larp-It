class_name HackEffect
extends Control
## Base de tous les effets de hack. Chaque hack est une scene dont la racine porte un
## script qui herite de cette classe et surcharge `_start()` (et `_cleanup()` au besoin).
##
## Deux familles (voir HackDef.Kind) :
##   OVERLAY : la scene est ajoutee par-dessus tout le bureau (Desktop.hack_layer),
##             en plein ecran. Elle appelle `finish()` quand elle a fini de nuire.
##   PAGE    : la scene est ajoutee par-dessus la page web affichee
##             (Browser.page_hack_layer). Elle est detruite quand la victime quitte la
##             page, et recreee a l'identique (meme graine) si elle y revient.
##             `_cleanup()` doit remettre la page dans son etat normal.
##
## Les tirages aleatoires passent par `rng` : il est initialise avec la graine envoyee
## par l'hote, ce qui rend un hack de page reproductible d'une visite a l'autre.

signal finished

var desktop: Desktop
var browser: Browser
var definition: HackDef
var rng := RandomNumberGenerator.new()

var _cleaned := false


func _init() -> void:
	add_to_group(&"keep_colors")  # une brique blanche reste blanche en mode sombre (voir DarkMode)


## Appele par le jeu juste avant l'ajout dans l'arbre de scene.
func setup(p_desktop: Desktop, p_browser: Browser, p_definition: HackDef, hack_seed: int) -> void:
	desktop = p_desktop
	browser = p_browser
	definition = p_definition
	rng.seed = hack_seed


func _ready() -> void:
	add_to_group(&"active_hacks")  # Game previent l'hote quand plus aucun hack n'est actif
	_start()


func _exit_tree() -> void:
	_run_cleanup()


## A surcharger : lance l'effet.
func _start() -> void:
	pass


## A surcharger : annule tout ce que l'effet a modifie en dehors de sa propre scene
## (blocs de la page deplaces, textes remplaces, sons en boucle...).
func _cleanup() -> void:
	pass


## Termine l'effet et le retire.
func finish() -> void:
	if is_queued_for_deletion():
		return
	_run_cleanup()
	finished.emit()
	queue_free()


func _run_cleanup() -> void:
	if _cleaned:
		return
	_cleaned = true
	remove_from_group(&"active_hacks")
	_cleanup()
