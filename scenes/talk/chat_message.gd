class_name ChatMessage
extends RichTextLabel
## Une ligne du chat du direct : le nom de l'auteur en couleur, puis son message.

## Duree de l'apparition, en secondes.
@export var fade_time: float = 0.2


func setup(author: String, message: String, color: Color = Color.WHITE) -> void:
	# Un nom trop sombre serait illisible sur le fond du chat : on l'eclaircit.
	var readable := color.lightened(0.35) if color.get_luminance() < 0.45 else color
	text = "[b][color=#%s]%s[/color][/b]  %s" % [readable.to_html(false), _escape(author), _escape(message)]
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, fade_time)


## Empeche un message de contenir des balises de mise en forme.
func _escape(raw: String) -> String:
	return raw.replace("[", "[lb]")
