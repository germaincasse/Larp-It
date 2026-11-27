class_name PageBlock
extends Control
## Un bloc de contenu d'une page web : titre, paragraphe, element de liste ou image.
## Les quatre variantes sont des scenes (block_*.tscn) qui partagent ce script.

signal link_clicked(url: String)

const MAX_IMAGE_HEIGHT := 480.0

@export var text_label: RichTextLabel
@export var heading_label: Label
@export var image_rect: TextureRect
@export var caption_label: Label
@export var web: WebClient

## Texte d'origine du bloc (BBCode), garde pour les hacks qui trafiquent le contenu.
var source_text := ""


func _ready() -> void:
	if text_label != null:
		text_label.meta_clicked.connect(func(meta: Variant) -> void: link_clicked.emit(str(meta)))


func set_text(bbcode: String) -> void:
	source_text = bbcode
	display_text(bbcode)


## Change le texte affiche sans toucher a `source_text` (pour les hacks).
func display_text(bbcode: String) -> void:
	if text_label != null:
		text_label.text = bbcode
	elif heading_label != null:
		heading_label.text = bbcode.replace("[lb]", "[")


## Charge l'image en arriere-plan. Le bloc reste cache si elle n'arrive pas.
func load_image(url: String, caption: String) -> void:
	visible = false
	if image_rect == null or web == null:
		return
	if caption_label != null:
		caption_label.text = caption.left(160)
		caption_label.visible = not caption.is_empty()
	var reply := await web.fetch(url, 8.0, 5_000_000)
	if not reply["ok"]:
		return
	var image := WebClient.decode_image(reply["body"])
	if image == null or image.get_width() < 100 or image.get_height() < 60:
		return
	if image.get_height() > 960:
		var ratio := 960.0 / image.get_height()
		image.resize(int(image.get_width() * ratio), 960, Image.INTERPOLATE_BILINEAR)
	image_rect.texture = ImageTexture.create_from_image(image)
	image_rect.custom_minimum_size.y = minf(float(image.get_height()), MAX_IMAGE_HEIGHT)
	visible = true
