extends SceneTree
## Anime les gabarits de bannieres de banners.sh en GIF qui bouclent.
## Args : echelle gabarit1.svg sortie1.gif [gabarit2.svg sortie2.gif ...]
## Dans un gabarit :
##   {{L i}} / {{M i}}   lettre i de la ligne 1 / 2 : saute a son tour, en vague
##   {{R amp phase cx cy}}  se balance de amp degres autour de (cx, cy), decale de phase (rad)

const GW := preload("res://tools/capsule/gif_writer.gd")
const FRAMES := 36
const DELAY_CS := 5  # 36 x 50 ms : une boucle de 1,8 s
## Saut d'une lettre : hauteur (unites des glyphes, police a 200 px) et part de la boucle.
const HOP := 30.0
const HOP_SPAN := 0.22
## Toute la vague tient dans cette part de la boucle ; le reste est un temps de repos.
const WAVE_SPAN := 0.55
## Fond de la page Steam : le GIF n'a pas de transparence, les coins arrondis et l'ombre
## de la carte se posent donc sur cette couleur.
const STEAM_BLUE := Color("#1B2838")

var _letters := RegEx.create_from_string("\\{\\{([LM]) (\\d+)\\}\\}")
var _rotations := RegEx.create_from_string("\\{\\{R ([-\\d.]+) ([-\\d.]+) ([-\\d.]+) ([-\\d.]+)\\}\\}")


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var scale := float(a[0])
	for i in range(1, a.size() - 1, 2):
		var tpl := FileAccess.get_file_as_string(a[i])
		var counts := {"L": 0, "M": 0}
		for m in _letters.search_all(tpl):
			counts[m.get_string(1)] = maxi(int(counts[m.get_string(1)]), int(m.get_string(2)) + 1)
		var frames: Array[Image] = []
		for f in FRAMES:
			var img := Image.new()
			img.load_svg_from_string(_frame(tpl, float(f) / FRAMES, counts), scale)
			var flat := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
			flat.fill(STEAM_BLUE)
			flat.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
			flat.convert(Image.FORMAT_RGB8)
			frames.append(flat)
		var data: PackedByteArray = GW.encode(frames, DELAY_CS)
		FileAccess.open(a[i + 1], FileAccess.WRITE).store_buffer(data)
		print(a[i + 1], " -> ", frames[0].get_size(), " ", data.size() / 1024, " KB")
	quit()


func _frame(tpl: String, t: float, counts: Dictionary) -> String:
	var out := tpl
	# les {{R}} d'abord : leurs valeurs ne contiennent pas d'accolades
	for m in _rotations.search_all(tpl):
		var angle := float(m.get_string(1)) * sin(TAU * t + float(m.get_string(2)))
		out = out.replace(m.get_string(), "rotate(%.2f %s %s)" % [angle, m.get_string(3), m.get_string(4)])
	for m in _letters.search_all(tpl):
		var line := m.get_string(1)
		var k := int(m.get_string(2))
		# la ligne 2 part juste apres la ligne 1
		var before: int = 0 if line == "L" else counts["L"]
		var start := WAVE_SPAN * (k + before) / float(int(counts["L"]) + int(counts["M"]))
		var p := fposmod(t - start, 1.0)
		var dy := -HOP * sin(PI * p / HOP_SPAN) if p < HOP_SPAN else 0.0
		if line == "M":
			dy *= 0.7
		out = out.replace(m.get_string(), "translate(0 %.2f)" % dy)
	return out
