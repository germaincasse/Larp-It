class_name PageArticle
extends VBoxContainer
## Page de contenu : une vraie page web passee en "mode lecture".
## Le contenu est une suite de blocs (scenes block_*.tscn) ajoutes sous `Blocks`.
## En tete : le menu principal du site (liens), et pour un long article, un sommaire
## cliquable qui fait defiler jusqu'a la section.

signal link_clicked(url: String)

## Prefixe des liens du sommaire ("toc:3" = quatrieme section) : jamais une vraie adresse.
const TOC_LINK := "toc:"

@export var heading_scene: PackedScene
## Titres de niveau inferieur aux sections principales (h3, h4...).
@export var subheading_scene: PackedScene
@export var text_scene: PackedScene
@export var list_item_scene: PackedScene
@export var quote_scene: PackedScene
@export var table_scene: PackedScene
@export var toc_scene: PackedScene
@export var image_scene: PackedScene
## Nombre minimal de sections principales pour afficher un sommaire.
@export var toc_min_sections: int = 4
## Quantite de texte (caracteres) a partir de laquelle un article merite un sommaire.
@export var toc_min_text: int = 2500
## Nombre maximal de liens du menu du site.
@export var menu_max_links: int = 7

var _toc_targets: Array[Control] = []

@onready var _site: Label = %Site
@onready var _menu: RichTextLabel = %Menu
@onready var _title: Label = %Title
@onready var _blocks: VBoxContainer = %Blocks
@onready var _footer: Label = %Footer


func _ready() -> void:
	_menu.meta_clicked.connect(func(meta: Variant) -> void: link_clicked.emit(str(meta)))


## `blocks` : format de HtmlReader (et de WebExtractors.READ_PAGE). `lead_image` :
## illustration placee en tete (optionnelle). `nav` : menu du site [{ "text", "url" }].
## `referer` : adresse de la page, envoyee avec les demandes d'images.
func show_article(title: String, host: String, blocks: Array, footer: String, lead_image: String = "",
		nav: Array = [], referer: String = "") -> void:
	_site.text = host
	_title.text = title
	_footer.text = footer
	_footer.visible = not footer.is_empty()
	_show_menu(nav)
	for child in _blocks.get_children():
		_blocks.remove_child(child)
		child.queue_free()
	_toc_targets.clear()
	if not lead_image.is_empty():
		_add_image(lead_image, "", referer)
	var top_level := _top_heading_level(blocks)
	var toc: PageBlock = _add_text(toc_scene, "") if _wants_toc(blocks, top_level) else null
	var toc_titles := PackedStringArray()
	for block: Dictionary in blocks:
		var text := str(block.get("text", ""))
		match str(block.get("type", "")):
			"h":
				var main := int(block.get("level", 2)) <= top_level
				var heading := _add_text(heading_scene if main else subheading_scene, text)
				if main:
					_toc_targets.append(heading)
					toc_titles.append("[url=%s%d]%s[/url]" % [TOC_LINK, toc_titles.size(), text])
			"p":
				_add_text(text_scene, text)
			"li":
				_add_text(list_item_scene, text).set_marker(str(block.get("marker", "")), int(block.get("depth", 0)))
			"quote":
				_add_text(quote_scene, text)
			"table":
				_add_text(table_scene, _table_bbcode(block.get("rows", [])))
			"img":
				_add_image(str(block["src"]), _caption_of(block), referer)
	if toc != null:
		toc.set_text("   ·   ".join(toc_titles))


func get_blocks() -> Array[Control]:
	var blocks: Array[Control] = [_title]
	for child: Control in _blocks.get_children():
		if child.visible:
			blocks.append(child)
	return blocks


func _add_text(scene: PackedScene, bbcode: String) -> PageBlock:
	var block := scene.instantiate() as PageBlock
	_blocks.add_child(block)
	block.set_text(bbcode)
	block.link_clicked.connect(_on_link_clicked)
	return block


func _add_image(url: String, caption: String, referer: String) -> void:
	var block := image_scene.instantiate() as PageBlock
	_blocks.add_child(block)
	block.load_image(url, caption, referer)


func _on_link_clicked(url: String) -> void:
	if url.begins_with(TOC_LINK):
		_scroll_to(int(url.substr(TOC_LINK.length())))
	else:
		link_clicked.emit(url)


## Menu du site : une ligne de liens discrete dans le bandeau, a droite du nom du site.
func _show_menu(nav: Array) -> void:
	var links := PackedStringArray()
	for link: Variant in nav:
		if link is Dictionary and links.size() < menu_max_links:
			var url := str(link.get("url", ""))
			var text := HtmlReader.escape_bbcode(str(link.get("text", "")).left(26))
			if url.begins_with("http") and not text.is_empty():
				links.append("[url=%s]%s[/url]" % [url.replace("[", "%5B").replace("]", "%5D"), text])
	_menu.text = "[right]%s[/right]" % "     ".join(links)
	_menu.visible = not links.is_empty()


## Niveau des sections principales : le plus grand titre present dans le contenu (les sites
## commencent leurs sections en h2, h3 ou meme h4).
func _top_heading_level(blocks: Array) -> int:
	var top := 6
	for block: Dictionary in blocks:
		if str(block.get("type", "")) == "h":
			top = mini(top, int(block.get("level", 2)))
	return top


func _wants_toc(blocks: Array, top_level: int) -> bool:
	var sections := 0
	var text := 0
	for block: Dictionary in blocks:
		text += int(block.get("length", 0))
		if str(block.get("type", "")) == "h" and int(block.get("level", 2)) <= top_level:
			sections += 1
	return sections >= toc_min_sections and text >= toc_min_text


## Legende d'une image : celle de la page, sinon son texte alternatif s'il est court et
## parlant (pas un nom de fichier).
func _caption_of(block: Dictionary) -> String:
	var caption := str(block.get("caption", ""))
	if not caption.is_empty():
		return caption
	var alt := str(block.get("alt", "")).strip_edges()
	if alt.length() < 4 or alt.length() > 140 or alt.contains("_") or alt.get_extension().length() in [3, 4]:
		return ""
	return alt


## Tableau simple en BBCode : une ligne sur deux plus claire, premiere colonne en gras
## pour les fiches a deux colonnes (libelle, valeur).
func _table_bbcode(rows: Array) -> String:
	var columns := 1
	for row: Variant in rows:
		if row is Array:
			columns = maxi(columns, (row as Array).size())
	var out := "[table=%d]" % columns
	var index := 0
	for row: Variant in rows:
		if not row is Array:
			continue
		var background := "#ffffff14" if index % 2 == 0 else "#ffffff08"
		for column in columns:
			var cell := str((row as Array)[column]) if column < (row as Array).size() else ""
			if columns == 2 and column == 0 and not cell.is_empty():
				cell = "[b]%s[/b]" % cell
			var expand := 2 if columns == 2 and column == 1 else 1
			out += "[cell expand=%d bg=%s padding=10,5,10,5]%s[/cell]" % [expand, background, cell]
		index += 1
	return out + "[/table]"


## Fait defiler la page jusqu'a la section `index` du sommaire.
func _scroll_to(index: int) -> void:
	if index < 0 or index >= _toc_targets.size() or not is_instance_valid(_toc_targets[index]):
		return
	var scroll: ScrollContainer = null
	var parent := get_parent()
	while parent != null and scroll == null:
		scroll = parent as ScrollContainer
		parent = parent.get_parent()
	if scroll == null or scroll.get_child_count() == 0:
		return
	var content := scroll.get_child(0) as Control
	var target := _toc_targets[index]
	var offset := (content.get_global_transform().affine_inverse() * target.global_position).y
	scroll.scroll_vertical = maxi(int(offset) - 12, 0)
