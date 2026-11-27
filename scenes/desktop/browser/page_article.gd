class_name PageArticle
extends VBoxContainer
## Page de contenu : une vraie page web passee en "mode lecture".
## Le contenu est une suite de blocs (scenes block_*.tscn) ajoutes sous `Blocks`.

signal link_clicked(url: String)

@export var heading_scene: PackedScene
@export var text_scene: PackedScene
@export var list_item_scene: PackedScene
@export var image_scene: PackedScene

@onready var _site: Label = %Site
@onready var _title: Label = %Title
@onready var _blocks: VBoxContainer = %Blocks
@onready var _footer: Label = %Footer


## `blocks` : format de HtmlReader. `lead_image` : illustration placee en tete (optionnelle).
func show_article(title: String, host: String, blocks: Array, footer: String, lead_image: String = "") -> void:
	_site.text = host
	_title.text = title
	_footer.text = footer
	_footer.visible = not footer.is_empty()
	for child in _blocks.get_children():
		_blocks.remove_child(child)
		child.queue_free()
	if not lead_image.is_empty():
		_add_image(lead_image, "")
	for block: Dictionary in blocks:
		match str(block.get("type", "")):
			"h":
				_add_text(heading_scene, str(block["text"]))
			"p":
				_add_text(text_scene, str(block["text"]))
			"li":
				_add_text(list_item_scene, str(block["text"]))
			"img":
				_add_image(str(block["src"]), str(block.get("alt", "")))


func get_blocks() -> Array[Control]:
	var blocks: Array[Control] = [_title]
	for child: Control in _blocks.get_children():
		if child.visible:
			blocks.append(child)
	return blocks


func _add_text(scene: PackedScene, bbcode: String) -> void:
	var block := scene.instantiate() as PageBlock
	_blocks.add_child(block)
	block.set_text(bbcode)
	block.link_clicked.connect(func(url: String) -> void: link_clicked.emit(url))


func _add_image(url: String, caption: String) -> void:
	var block := image_scene.instantiate() as PageBlock
	_blocks.add_child(block)
	block.load_image(url, caption)
