class_name PageBlock
extends Control
## Un bloc de contenu d'une page web : titre, paragraphe, element de liste, citation,
## tableau, sommaire ou image. Les variantes sont des scenes (block_*.tscn) qui partagent
## ce script.

signal link_clicked(url: String)

## Hauteur maximale d'une image affichee, en pixels : une grande photo ne doit pas
## remplir tout l'ecran du joueur.
const MAX_IMAGE_HEIGHT := 480.0
## Au-dela, l'image est reduite des son decodage : la colonne de texte n'est pas plus large,
## et une photo de 4000 pixels couterait de la memoire pour rien.
const MAX_DECODED_WIDTH := 1000
const MAX_DECODED_HEIGHT := 1400
## En dessous, c'est une icone ou un pixel de suivi : on ne l'affiche pas.
const MIN_IMAGE_SIZE := Vector2i(120, 80)
const MAX_IMAGE_BYTES := 6_000_000
const IMAGE_TIMEOUT := 8.0
## Formats demandes aux sites : ceux que le jeu sait decoder (pas d'AVIF).
const IMAGE_ACCEPT := "Accept: image/webp,image/png,image/jpeg,image/*;q=0.8,*/*;q=0.5"
## Retrait par niveau d'imbrication d'une liste, en pixels.
const LIST_INDENT := 30.0

@export var text_label: RichTextLabel
@export var heading_label: Label
@export var image_rect: TextureRect
@export var caption_label: Label
@export var web: WebClient
## (element de liste) puce ou numero.
@export var marker_label: Label

## Texte d'origine du bloc (BBCode), garde pour les hacks qui trafiquent le contenu.
var source_text := ""
## Vrai tant que l'image se telecharge ou se decode.
var loading := false

var _image_url := ""
var _image_size := Vector2.ZERO
var _tried_browser := false
var _decode_task := -1
## Resultat du decodage, rempli par le thread de decodage.
var _decoded: Array[Image] = [null]


func _ready() -> void:
	set_process(false)
	if text_label != null:
		text_label.meta_clicked.connect(func(meta: Variant) -> void: link_clicked.emit(str(meta)))
	if image_rect != null:
		resized.connect(_fit_image)


func _exit_tree() -> void:
	# Une tache de thread jamais recuperee fait planter le jeu a la fermeture.
	if _decode_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_decode_task)
		_decode_task = -1


func _process(_delta: float) -> void:
	if _decode_task < 0 or not WorkerThreadPool.is_task_completed(_decode_task):
		return
	WorkerThreadPool.wait_for_task_completion(_decode_task)
	_decode_task = -1
	set_process(false)
	_on_decoded(_decoded[0])


func set_text(bbcode: String) -> void:
	source_text = bbcode
	display_text(bbcode)


## Change le texte affiche sans toucher a `source_text` (pour les hacks).
func display_text(bbcode: String) -> void:
	if text_label != null:
		text_label.text = bbcode
	elif heading_label != null:
		heading_label.text = bbcode.replace("[lb]", "[")


## (element de liste) `marker` : "3." pour une liste numerotee, "" pour une puce.
## `depth` : niveau d'imbrication, 0 pour une liste simple.
func set_marker(marker: String, depth: int) -> void:
	if marker_label == null:
		return
	marker_label.text = marker if not marker.is_empty() else ("•" if depth == 0 else "◦")
	marker_label.custom_minimum_size.x = 36.0 + LIST_INDENT * clampi(depth, 0, 3)


## Charge l'image en arriere-plan. Le bloc reste cache si elle n'arrive pas.
## `url` : adresse http(s) ou image deja convertie par le navigateur cache ("data:").
## `referer` : la page qui affiche l'image (certains sites refusent leurs images sans elle).
func load_image(url: String, caption: String, referer: String = "") -> void:
	visible = false
	if image_rect == null or web == null:
		return
	if caption_label != null:
		caption_label.text = caption.left(220)
		caption_label.visible = not caption.is_empty()
	_image_url = url
	loading = true
	if url.begins_with("data:image/"):
		_decode_async(Marshalls.base64_to_raw(url.get_slice(",", 1)))
		return
	var headers := PackedStringArray([IMAGE_ACCEPT])
	if referer.begins_with("http"):
		headers.append("Referer: " + referer)
	var reply := await web.fetch(url, IMAGE_TIMEOUT, MAX_IMAGE_BYTES, "", headers)
	_decode_async(reply["body"] if reply["ok"] else PackedByteArray())


## Decode dans un thread : une grande photo prend plusieurs dizaines de millisecondes,
## de quoi faire sauter des images au jeu.
func _decode_async(bytes: PackedByteArray) -> void:
	if bytes.is_empty() or not is_inside_tree():
		_on_decoded(null)
		return
	var box := _decoded
	box[0] = null
	_decode_task = WorkerThreadPool.add_task(func() -> void: box[0] = PageBlock.decode(bytes))
	set_process(true)


## Octets d'une image vers une Image prete a afficher (reduite si besoin), ou null.
## Sans acces a l'arbre de scene : tourne dans un thread.
static func decode(bytes: PackedByteArray) -> Image:
	var image := WebClient.decode_image(bytes)
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	var ratio := minf(float(MAX_DECODED_WIDTH) / image.get_width(), float(MAX_DECODED_HEIGHT) / image.get_height())
	if ratio < 1.0:
		image.resize(maxi(int(image.get_width() * ratio), 1), maxi(int(image.get_height() * ratio), 1),
			Image.INTERPOLATE_BILINEAR)
	return image


func _on_decoded(image: Image) -> void:
	# Le jeu n'a pas pu la lire (format AVIF ou GIF, site qui refuse les requetes du jeu) :
	# le navigateur cache, lui, y arrive souvent.
	# Autoload cherche dans l'arbre (et pas par son nom global) : ce script reste utilisable
	# dans les outils et les tests lances sans les autoloads.
	var hidden_browser := get_node_or_null(^"/root/HiddenBrowser") if is_inside_tree() else null
	if image == null and not _tried_browser and _image_url.begins_with("http") \
			and hidden_browser != null and bool(hidden_browser.get("available")):
		_tried_browser = true
		hidden_browser.call("fetch_image", _image_url, _decode_async)
		return
	loading = false
	if image == null:
		print("[web] image illisible : %s" % _image_url.left(140))
		return
	if image.get_width() < MIN_IMAGE_SIZE.x or image.get_height() < MIN_IMAGE_SIZE.y:
		return
	image_rect.texture = ImageTexture.create_from_image(image)
	_image_size = Vector2(image.get_size())
	visible = true
	_fit_image()


## Hauteur de l'image a la largeur de la colonne, sans l'agrandir ni depasser MAX_IMAGE_HEIGHT :
## une image large ne laisse pas de grandes bandes vides au-dessus et en dessous.
func _fit_image() -> void:
	if image_rect == null or _image_size.x <= 0.0:
		return
	var width := size.x if size.x > 0.0 else float(MAX_DECODED_WIDTH)
	image_rect.custom_minimum_size.y = roundf(minf(_image_size.y * minf(1.0, width / _image_size.x), MAX_IMAGE_HEIGHT))
