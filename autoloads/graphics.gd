extends Node
## Qualite graphique (autoload Graphics), d'apres Profile.graphics_level() : en entrant dans
## l'arbre, chaque lumiere, environnement et vue 3D perd les effets trop chers pour ce niveau.
## Les scenes gardent leurs reglages d'origine (niveau High), retenus dans les metas.
##
## Niveau "Auto" : on part de High et on descend d'un cran quand le jeu rame. Le type de
## carte ne suffit pas : en D3D12, Godot annonce aussi les puces integrees comme dediees.

enum { LOW, MEDIUM, HIGH }

## Hauteur maximale du rendu 3D en pixels, par niveau (0 = celle de la fenetre). L'interface
## reste toujours a la pleine resolution.
const MAX_LINES: PackedInt32Array = [720, 1080, 0]
## Auto : une image plus longue que ca est lente, et il en faut SLOW_FRAMES de plus que
## d'images fluides pour descendre (un chargement isole ne compte donc presque pas).
const SLOW_FRAME := 1.0 / 48.0
const SLOW_FRAMES := 90

var _level := HIGH
var _slow := 0


func _ready() -> void:
	_level = Profile.graphics_level()
	get_tree().node_added.connect(_apply)
	Profile.changed.connect(_refresh)
	_apply(get_tree().root)
	set_process(DisplayServer.get_name() != "headless")


func _process(delta: float) -> void:
	var capped := Engine.max_fps > 0 and Engine.max_fps < 60
	if Profile.graphics != Profile.GRAPHICS_AUTO or _level == LOW or capped or not DisplayServer.window_is_focused():
		_slow = 0
		return
	_slow = maxi(_slow + (1 if delta > SLOW_FRAME else -1), 0)
	if _slow >= SLOW_FRAMES:
		Profile.lower_auto_graphics()


func _refresh() -> void:
	if _level == Profile.graphics_level():
		return
	_level = Profile.graphics_level()
	_slow = 0
	_apply(get_tree().root)
	for node in get_tree().root.find_children("*", "", true, false):
		_apply(node)


func _apply(node: Node) -> void:
	if node is Light3D:
		# Une ombre d'OmniLight redessine la salle six fois : reservee a High.
		_allow(node, &"shadow_enabled", _level == HIGH or _level == MEDIUM and not node is OmniLight3D)
	elif node is WorldEnvironment and (node as WorldEnvironment).environment != null:
		var environment := (node as WorldEnvironment).environment
		_allow(environment, &"ssao_enabled", _level == HIGH)
		_allow(environment, &"volumetric_fog_enabled", _level >= MEDIUM)
	elif node is Viewport and int(_original(node, &"msaa_3d")) != Viewport.MSAA_DISABLED:  # les autres sont en 2D
		var viewport := node as Viewport
		viewport.msaa_3d = mini(_original(node, &"msaa_3d"), _level) as Viewport.MSAA  # LOW : sans, MEDIUM : 2x
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if _level == LOW else Viewport.SCREEN_SPACE_AA_DISABLED
		var fit := _fit_resolution.bind(viewport)
		if not viewport.size_changed.is_connected(fit):
			viewport.size_changed.connect(fit)
		_fit_resolution(viewport)


func _fit_resolution(viewport: Viewport) -> void:
	var height: int = viewport.get(&"size").y  # Window et SubViewport l'ont, pas Viewport
	var lines := MAX_LINES[_level]
	viewport.scaling_3d_scale = minf(1.0, float(lines) / maxi(height, 1)) if lines > 0 else 1.0


func _allow(object: Object, property: StringName, allowed: bool) -> void:
	object.set(property, allowed and bool(_original(object, property)))


## Valeur donnee par la scene, retenue avant le premier changement.
func _original(object: Object, property: StringName) -> Variant:
	if not object.has_meta(property):
		object.set_meta(property, object.get(property))
	return object.get_meta(property)
