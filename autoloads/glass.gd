extends Node
## Matiere "verre liquide" (autoload Glass) : tout panneau dont la variation de theme est
## dans STYLES recoit, en entrant dans l'arbre, le shader assets/shaders/glass.gdshader.
## Verre clair facon "Office OS" (texte sombre), HUD comme fenetres de l'OS.

const SHADER := preload("res://assets/shaders/glass.gdshader")

## Variation de theme -> reglages du verre. radius < 0 : pilule (moitie de la hauteur).
## Plus la surface est grande, plus le verre est epais (flou et teinte plus forts).
## Office OS : coins droits du theme (6-10 px), ni lentille ni lueur, juste un liseret gris net.
const RIM := Color(0.749, 0.769, 0.8)
const STYLES := {
	&"HudPill": {"tint": Color(0.961, 0.965, 0.973, 0.94), "blur": 3.5, "radius": 6.0, "rim": 1.0, "rim_color": RIM, "refraction": 0.0, "glow": 0.0},
	&"HudPanel": {"tint": Color(0.961, 0.965, 0.973, 0.94), "blur": 4.0, "radius": 8.0, "rim": 1.0, "rim_color": RIM, "refraction": 0.0, "glow": 0.0},
	&"HudCard": {"tint": Color(0.961, 0.965, 0.973, 0.97), "blur": 5.0, "radius": 10.0, "rim": 1.0, "rim_color": RIM, "refraction": 0.0, "glow": 0.0},
	&"OsWindow": {"tint": Color(0.961, 0.965, 0.973, 0.97), "blur": 5.0, "radius": 8.0, "rim": 1.0, "rim_color": RIM, "refraction": 0.0, "glow": 0.0},
	&"OsTaskbar": {"tint": Color(0.961, 0.965, 0.973, 0.94), "blur": 4.0, "radius": 10.0, "rim": 1.0, "rim_color": RIM, "refraction": 0.0, "glow": 0.0},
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
	for key: String in ["tint", "blur", "rim", "rim_color", "refraction", "glow", "shadow_size"]:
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
