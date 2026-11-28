extends Node
## Matiere "verre liquide" (autoload Glass) : tout panneau dont la variation de theme est
## dans STYLES recoit, en entrant dans l'arbre, le shader assets/shaders/glass.gdshader.
## Verre noir partout (texte clair), HUD comme fenetres de l'OS.

const SHADER := preload("res://assets/shaders/glass.gdshader")

## Variation de theme -> reglages du verre. radius < 0 : pilule (moitie de la hauteur).
## Plus la surface est grande, plus le verre est epais (flou et teinte plus forts).
const STYLES := {
	&"HudPill": {"tint": Color(0.05, 0.05, 0.09, 0.58), "blur": 3.5, "radius": -1.0, "rim": 0.55},
	&"HudPanel": {"tint": Color(0.05, 0.05, 0.09, 0.58), "blur": 4.0, "radius": 22.0, "rim": 0.5},
	&"HudCard": {"tint": Color(0.05, 0.05, 0.09, 0.66), "blur": 5.0, "radius": 30.0, "rim": 0.5},
	&"OsWindow": {"tint": Color(0.04, 0.04, 0.07, 0.72), "blur": 5.0, "radius": 18.0, "rim": 0.6},
	&"OsTaskbar": {"tint": Color(0.05, 0.05, 0.09, 0.5), "blur": 4.0, "radius": 22.0, "rim": 0.55},
}


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	var control := node as Control
	if control != null and STYLES.has(control.theme_type_variation):
		apply(control, STYLES[control.theme_type_variation])


## Pose le verre sur un Control (deja fait seul pour les variations de STYLES).
static func apply(control: Control, style: Dictionary) -> void:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key: String in ["tint", "blur", "rim", "refraction", "shadow_size"]:
		if style.has(key):
			material.set_shader_parameter(key, style[key])
	if style.has("shadow_size"):
		material.set_shader_parameter("shadow_alpha", 0.28)
	control.material = material
	var fit := func() -> void:
		material.set_shader_parameter("rect_size", control.size)
		var radius: float = style.get("radius", 20.0)
		material.set_shader_parameter("radius", minf(control.size.x, control.size.y) / 2.0 if radius < 0.0 else radius)
	control.resized.connect(fit)
	fit.call()
