class_name SubjectImageFetcher
extends Node
## (hote) Trouve l'image d'un sujet pour l'ecran geant : premier resultat d'une recherche
## d'images (Bing Images, filtre adulte strict), avec l'image principale de l'article
## Wikipedia en secours. L'image est
## reduite et renvoyee en JPEG compact, pret a etre envoye aux autres joueurs.

const MAX_SIDE := 720
const JPG_QUALITY := 0.82
## Nombre de resultats de la recherche d'images essayes avant de passer a Wikipedia.
const SEARCH_ATTEMPTS := 3

## Edition de Wikipedia interrogee pour l'image de secours (code de langue).
var wiki_lang := "en"

var _web := WebClient.new()


func _ready() -> void:
	add_child(_web)


## `subject` : { "name": String, "wiki": String }. Renvoie un JPEG, ou un tableau vide.
## `theme` : theme de la manche, place en tete de la recherche d'images ("" : le sujet seul).
func fetch(subject: Dictionary, theme: String = "") -> PackedByteArray:
	var subject_name := str(subject.get("name", ""))
	var query := subject_name if theme.strip_edges().is_empty() else "%s %s" % [theme.strip_edges(), subject_name]
	var candidates := await _search_image_urls(query)
	candidates.resize(mini(candidates.size(), SEARCH_ATTEMPTS))
	var wiki_url := await _wikipedia_image_url(str(subject.get("wiki", subject_name)))
	if not wiki_url.is_empty():
		candidates.append(wiki_url)
	for url in candidates:
		var reply := await _web.fetch(url, 8.0, 8_000_000)
		if not reply["ok"]:
			continue
		var image := WebClient.decode_image(reply["body"])
		if image != null and image.get_width() >= 120 and image.get_height() >= 120:
			return _to_jpg(image)
	return PackedByteArray()


func _search_image_urls(query: String) -> PackedStringArray:
	var urls := PackedStringArray()
	if query.is_empty():
		return urls
	var reply := await _web.fetch(
		"https://www.bing.com/images/search?q=%s&form=HDRSC2&first=1&adlt=strict" % query.uri_encode())
	if not reply["ok"]:
		return urls
	var html := (reply["body"] as PackedByteArray).get_string_from_utf8()
	var pattern := RegEx.create_from_string("murl&quot;:&quot;(.*?)&quot;")
	for found in pattern.search_all(html):
		var url := found.get_string(1).replace("&amp;", "&")
		if url.begins_with("http") and not url.to_lower().get_extension().begins_with("gif"):
			urls.append(url)
	return urls


func _wikipedia_image_url(title: String) -> String:
	if title.is_empty():
		return ""
	var reply := await _web.fetch(
		"https://%s.wikipedia.org/w/api.php?action=query&format=json&redirects=1&prop=pageimages&piprop=thumbnail&pithumbsize=%d&titles=%s"
		% [wiki_lang, MAX_SIDE, title.uri_encode()])
	if not reply["ok"]:
		return ""
	var parsed: Variant = JSON.parse_string((reply["body"] as PackedByteArray).get_string_from_utf8())
	if not parsed is Dictionary:
		return ""
	var pages: Dictionary = (parsed as Dictionary).get("query", {}).get("pages", {})
	for page: Dictionary in pages.values():
		var source := str(page.get("thumbnail", {}).get("source", ""))
		if not source.is_empty():
			return source
	return ""


func _to_jpg(image: Image) -> PackedByteArray:
	if image.is_compressed():
		image.decompress()
	var largest := maxi(image.get_width(), image.get_height())
	if largest > MAX_SIDE:
		var ratio := float(MAX_SIDE) / float(largest)
		image.resize(maxi(int(image.get_width() * ratio), 1), maxi(int(image.get_height() * ratio), 1),
			Image.INTERPOLATE_LANCZOS)
	# Les images transparentes sont posees sur du blanc (le JPEG n'a pas de transparence).
	image.convert(Image.FORMAT_RGBA8)
	var flat := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	flat.fill(Color.WHITE)
	flat.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
	flat.convert(Image.FORMAT_RGB8)
	return flat.save_jpg_to_buffer(JPG_QUALITY)
