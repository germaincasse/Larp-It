extends SceneTree
# Sort les contours des glyphes d'un texte en path SVG, pour les bannieres (banners.sh).
# Args : police texte taille sortie [graisse]
# graisse : axe "wght" d'une police variable (900 = black). Ecrit aussi la largeur et
# l'etendue verticale des contours (haut, bas), pour centrer les ecritures non latines.

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var ff := FontFile.new()
	ff.load_dynamic_font(a[0])
	var font: Font = ff
	var ts := TextServerManager.get_primary_interface()
	if a.size() > 4:
		var v := FontVariation.new()
		v.base_font = ff
		v.variation_opentype = {ts.name_to_tag("wght"): int(a[4])}
		font = v
	var text: String = a[1]
	var size := int(a[2])
	var sh := ts.create_shaped_text()
	ts.shaped_text_add_string(sh, text, font.get_rids(), size)
	var out := ""
	var x := 0.0
	var top := 0.0
	var bottom := 0.0
	for g in ts.shaped_text_get_glyphs(sh):
		if g.index == 0 and text.substr(g.start, 1).strip_edges() != "":
			push_error("glyphe absent de %s : %s" % [a[0].get_file(), text.substr(g.start, 1)])
		var c: Dictionary = ts.font_get_glyph_contours(g.font_rid, size, g.index)
		if not c.is_empty():
			out += "<!-- glyph -->" + _path(c, x + g.offset.x) + "\n"
			for p: Vector3 in c.points:
				top = minf(top, p.y)
				bottom = maxf(bottom, p.y)
		x += g.advance
	out += "<!-- width %f ascent %f top %f bottom %f -->\n" % [x, ts.shaped_text_get_ascent(sh), top, bottom]
	var f := FileAccess.open(a[3], FileAccess.WRITE)
	f.store_string(out)
	f.close()
	quit()

func _path(c: Dictionary, ox: float) -> String:
	var pts: PackedVector3Array = c.points
	var d := ""
	var start := 0
	for end in c.contours:
		var n: int = end - start + 1
		# on part d'un point "on-curve"
		var s := 0
		while s < n and int(pts[start + s].z) != 1:
			s += 1
		var p0 := pts[start + s]
		d += "M%.1f %.1f" % [p0.x + ox, p0.y]
		var i := 1
		while i <= n:
			var p := pts[start + (s + i) % n]
			if int(p.z) == 1:
				d += "L%.1f %.1f" % [p.x + ox, p.y]
				i += 1
			else:
				# conique : point de controle, l'extremite est le suivant ou le milieu
				var q := pts[start + (s + i + 1) % n]
				var e := Vector2(q.x, q.y) if int(q.z) == 1 else (Vector2(p.x, p.y) + Vector2(q.x, q.y)) * 0.5
				d += "Q%.1f %.1f %.1f %.1f" % [p.x + ox, p.y, e.x + ox, e.y]
				i += 2 if int(q.z) == 1 else 1
		d += "Z"
		start = end + 1
	return d
