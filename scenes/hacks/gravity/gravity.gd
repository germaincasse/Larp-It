extends HackEffect
## Hack "Gravite" (hack de page) : toute la page web (en-tete, titre, paragraphes, images,
## resultats de recherche, pied de page) tombe bloc apres bloc et s'entasse de travers en
## bas de la zone de page. On peut encore lire... en penchant la tete.
## Les blocs qui apparaissent apres coup (images chargees en arriere-plan) tombent a leur
## tour sur le tas : la page reste par terre tant que le hack est la.
## Quand la victime quitte la page, tout est remis en place ; si elle revient, ca
## retombe.
##
## Les blocs sont ranges par des conteneurs qui imposent leur position. On ne touche
## donc pas a leur position : on utilise la transformation "visuelle" de Godot 4.7
## (offset_transform_*), que les conteneurs laissent tranquille.

## Acceleration de la chute (pixels par seconde au carre).
@export var gravity: float = 3900.0
## Decalage maximal (secondes) entre le depart des differents blocs.
@export var max_start_delay: float = 0.9
## Inclinaison maximale (degres) d'un petit bloc dans le tas. Les blocs larges
## penchent moins, sinon ils sortiraient de l'ecran.
@export var max_tilt_degrees: float = 22.0
## Part de la hauteur d'un bloc cachee par le bloc pose dessus (0 = pas de chevauchement).
@export_range(0.0, 0.9) var pile_overlap: float = 0.45
## Hauteur minimale (pixels) visible de chaque bloc dans le tas.
@export var min_visible_height: float = 33.0
## Hauteur maximale du tas, en part de la hauteur de la zone de page (0,5 = la moitie).
## Au-dela, les blocs se chevauchent davantage pour que le tas reste en bas.
@export_range(0.1, 1.0) var max_pile_ratio: float = 0.65
## Rebond a l'atterrissage (0 = aucun, 1 = rebond parfait).
@export_range(0.0, 0.9) var bounce: float = 0.25
## Tous les combien (secondes) on regarde si de nouveaux blocs sont apparus.
@export var scan_interval: float = 0.25

## Un element par bloc : { block, delay, fallen, speed, landed, target, tilt }
var _falling: Array[Dictionary] = []
var _time := 0.0
var _scan_left := 0.0
## Haut du tas (y global) : le prochain bloc s'y pose.
var _cursor := 0.0
## Tassement du tas, calcule une fois au depart (voir _start).
var _squeeze := 1.0


func _start() -> void:
	var blocks := _page_blocks()
	# Les blocs du bas de la page tombent en premier : ils se retrouvent sous le tas.
	blocks.sort_custom(func(a: Control, b: Control) -> bool:
		return a.global_position.y > b.global_position.y)
	var area := page_area_rect()
	_cursor = area.end.y
	var steps := 0.0
	for block in blocks:
		steps += _step(block)
	# Si le tas est trop haut, on le tasse : il doit rester en bas de la page.
	_squeeze = minf(1.0, area.size.y * max_pile_ratio / maxf(steps, 1.0))
	for i in blocks.size():
		_drop(blocks[i], rng.randf_range(0.0, max_start_delay) + i * 0.04)


## Toute la page : les blocs de contenu (Browser.get_page_blocks) et les autres morceaux
## visibles de la page (en-tete, recherche, pied de page), sans leurs conteneurs.
func _page_blocks() -> Array[Control]:
	var blocks := browser.get_page_blocks()
	for child in browser.get_active_page().get_children():
		var part := child as Control
		if part == null or not part.visible or blocks.has(part):
			continue
		# Conteneur de blocs (meme si ses images chargent encore) : ses blocs tombent, pas lui.
		if blocks.any(func(block: Control) -> bool: return part.is_ancestor_of(block)) \
				or not part.find_children("*", "PageBlock", true, false).is_empty():
			continue
		blocks.append(part)
	# Pas encore mis en page (taille nulle) : il sera pris a un prochain passage.
	var laid_out: Array[Control] = []
	for block in blocks:
		if block.size.y > 0.0:
			laid_out.append(block)
	return laid_out


func _step(block: Control) -> float:
	return maxf(block.size.y * (1.0 - pile_overlap), min_visible_height)


## Fait tomber `block` sur le haut du tas, apres `delay` secondes.
func _drop(block: Control, delay: float) -> void:
	var area := page_area_rect()
	var width_factor := clampf(390.0 / maxf(block.size.x, 1.0), 0.25, 1.0)
	var tilt := deg_to_rad(rng.randf_range(-max_tilt_degrees, max_tilt_degrees) * width_factor)
	var free_x := maxf(area.size.x - block.size.x, 0.0)
	var center_x := area.position.x + block.size.x / 2.0 + free_x * rng.randf()
	# Les blocs plus larges que la page sont simplement decales de cote.
	if free_x <= 0.0:
		center_x = area.get_center().x + rng.randf_range(-90.0, 90.0)
	# Le tas ne monte pas plus haut que le haut de la page, meme avec des blocs ajoutes.
	var center_y := maxf(_cursor - block.size.y / 2.0, area.position.y + block.size.y / 2.0)
	_cursor = maxf(_cursor - _step(block) * _squeeze, area.position.y + min_visible_height)
	block.offset_transform_enabled = true
	block.offset_transform_visual_only = false  # un bouton tombe se clique la ou il est (UiMotion le met en visuel seulement)
	_falling.append({
		"block": block,
		"delay": _time + delay,
		"fallen": 0.0,
		"speed": 0.0,
		"landed": false,
		"target": Vector2(center_x, center_y),
		"tilt": tilt,
	})


## La zone de page visible, en coordonnees globales.
func page_area_rect() -> Rect2:
	return browser.page_hack_layer.get_global_rect()


func _process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	_time += delta
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = scan_interval
		_drop_new_blocks()
	for entry in _falling:
		if not is_instance_valid(entry["block"]):
			continue
		var block := entry["block"] as Control
		# Ecart entre la place normale du bloc (celle du conteneur) et sa place dans le tas.
		# On le recalcule a chaque image : si la victime fait defiler la page, le tas
		# reste en bas de l'ecran.
		var layout_center := _layout_center(block)
		var target: Vector2 = entry["target"]
		var drop := target.y - layout_center.y
		var progress := 1.0
		if _time >= float(entry["delay"]) and not bool(entry["landed"]):
			entry["speed"] = float(entry["speed"]) + gravity * delta
			entry["fallen"] = float(entry["fallen"]) + float(entry["speed"]) * delta
			if drop <= 0.0 or float(entry["fallen"]) >= drop:
				entry["fallen"] = maxf(drop, 0.0)
				if bounce > 0.0 and float(entry["speed"]) > 450.0:
					# Petit rebond : on repart vers le haut avec une partie de la vitesse.
					entry["speed"] = -float(entry["speed"]) * bounce
					entry["fallen"] = maxf(drop, 0.0) - 1.0
				else:
					entry["landed"] = true
		if bool(entry["landed"]):
			entry["fallen"] = drop
		elif drop > 0.0:
			progress = clampf(float(entry["fallen"]) / drop, 0.0, 1.0)
		else:
			progress = 1.0 if _time >= float(entry["delay"]) else 0.0
		var offset_y := float(entry["fallen"]) if drop > 0.0 else drop * progress
		var offset_x := (target.x - layout_center.x) * progress
		block.offset_transform_position = Vector2(offset_x, offset_y)
		block.offset_transform_rotation = float(entry["tilt"]) * progress


## Les blocs apparus depuis le debut (images arrivees, page affichee apres chargement)
## tombent a leur tour.
func _drop_new_blocks() -> void:
	var known: Dictionary = {}
	for entry in _falling:
		known[entry["block"]] = true
	for block in _page_blocks():
		if not known.has(block):
			_drop(block, rng.randf_range(0.0, 0.3))


func _layout_center(block: Control) -> Vector2:
	var parent := block.get_parent() as Control
	var origin := parent.global_position if parent != null else Vector2.ZERO
	return origin + block.position + block.size / 2.0


func _cleanup() -> void:
	for entry in _falling:
		if not is_instance_valid(entry["block"]):
			continue
		var block := entry["block"] as Control
		block.offset_transform_position = Vector2.ZERO
		block.offset_transform_rotation = 0.0
		block.offset_transform_enabled = false
