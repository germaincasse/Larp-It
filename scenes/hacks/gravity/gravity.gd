extends HackEffect
## Hack "Gravite" (hack de page) : tous les blocs de la page web (titre, paragraphes,
## resultats de recherche) tombent les uns apres les autres et s'entassent de travers
## en bas de la zone de page. On peut encore lire... en penchant la tete.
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

## Un element par bloc : { block, delay, fallen, speed, landed, target, tilt }
var _falling: Array[Dictionary] = []
var _time := 0.0


func _start() -> void:
	var blocks := browser.get_page_blocks()
	# Les blocs du bas de la page tombent en premier : ils se retrouvent sous le tas.
	blocks.sort_custom(func(a: Control, b: Control) -> bool:
		return a.global_position.y > b.global_position.y)
	var area := page_area_rect()
	var count := blocks.size()
	if count == 0:
		return
	var steps := 0.0
	for block in blocks:
		steps += maxf(block.size.y * (1.0 - pile_overlap), min_visible_height)
	# Si le tas est trop haut, on le tasse : il doit rester en bas de la page.
	var squeeze := minf(1.0, area.size.y * max_pile_ratio / maxf(steps, 1.0))
	var cursor := area.end.y
	for i in count:
		var block := blocks[i]
		var width_factor := clampf(390.0 / maxf(block.size.x, 1.0), 0.25, 1.0)
		var tilt := deg_to_rad(rng.randf_range(-max_tilt_degrees, max_tilt_degrees) * width_factor)
		var free_x := maxf(area.size.x - block.size.x, 0.0)
		var center_x := area.position.x + block.size.x / 2.0 + free_x * rng.randf()
		# Les blocs plus larges que la page sont simplement decales de cote.
		if free_x <= 0.0:
			center_x = area.get_center().x + rng.randf_range(-90.0, 90.0)
		var center_y := cursor - block.size.y / 2.0
		cursor -= maxf(block.size.y * (1.0 - pile_overlap), min_visible_height) * squeeze
		block.offset_transform_enabled = true
		_falling.append({
			"block": block,
			"delay": rng.randf_range(0.0, max_start_delay) + i * 0.04,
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
