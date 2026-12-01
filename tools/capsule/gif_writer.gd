class_name GifWriter
extends RefCounted
## Ecrit un GIF anime en boucle (les bannieres animees de la page Steam ; aucun encodeur
## GIF n'est installe ici). Palette globale de 256 couleurs, tiree des images elles-memes
## (couleurs les plus frequentes, a 5 bits par canal) ; chaque image n'ecrit que le
## rectangle qui a change depuis la precedente (l'image d'avant reste dessous).
## shortcut: palette par popularite sans tramage, assez pour des aplats et des degrades
## doux ; passer a une coupe mediane si un jour on anime de la photo.


## frames : Images de meme taille (RGBA8 ou RGB8) ; delay_cs : duree d'une image en centiemes.
static func encode(frames: Array[Image], delay_cs: int) -> PackedByteArray:
	var w := frames[0].get_width()
	var h := frames[0].get_height()
	var palette := _palette(frames)
	var cache := {}  # couleur RGB (entier) -> index de la palette
	var out := PackedByteArray()
	out.append_array("GIF89a".to_ascii_buffer())
	_u16(out, w)
	_u16(out, h)
	out.append_array(PackedByteArray([0xF7, 0, 0]))  # palette globale de 256 couleurs
	for c: int in palette:
		out.append_array(PackedByteArray([(c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF]))
	out.append_array(PackedByteArray([0x21, 0xFF, 0x0B]))  # boucle infinie (NETSCAPE2.0)
	out.append_array("NETSCAPE2.0".to_ascii_buffer())
	out.append_array(PackedByteArray([3, 1, 0, 0, 0]))
	var prev := PackedByteArray()
	for f: Image in frames:
		var idx := _indices(f, palette, cache)
		var rect := Rect2i(0, 0, w, h) if prev.is_empty() else _changed(prev, idx, w, h)
		prev = idx
		if rect.size.x == 0:
			rect = Rect2i(0, 0, 1, 1)  # rien n'a bouge : un pixel, pour garder le rythme
		out.append_array(PackedByteArray([0x21, 0xF9, 4, 0x04]))  # pas d'effacement entre images
		_u16(out, delay_cs)
		out.append_array(PackedByteArray([0, 0]))
		out.append(0x2C)
		_u16(out, rect.position.x)
		_u16(out, rect.position.y)
		_u16(out, rect.size.x)
		_u16(out, rect.size.y)
		out.append(0)
		var sub := PackedByteArray()
		sub.resize(rect.size.x * rect.size.y)
		var i := 0
		for y in range(rect.position.y, rect.end.y):
			var row := y * w
			for x in range(rect.position.x, rect.end.x):
				sub[i] = idx[row + x]
				i += 1
		out.append(8)
		_blocks(out, _lzw(sub))
		out.append(0)
	out.append(0x3B)
	return out


## 256 couleurs : les cases (5 bits par canal) les plus frequentes sur quelques images, chacune
## a la moyenne des vraies couleurs qui y tombent (un aplat ressort donc a sa couleur exacte).
static func _palette(frames: Array[Image]) -> PackedInt32Array:
	var buckets := {}  # case -> [nombre, somme R, somme G, somme B]
	var step := maxi(1, frames.size() / 6)
	for fi in range(0, frames.size(), step):
		var data := frames[fi].get_data()
		var bpp := 4 if frames[fi].get_format() == Image.FORMAT_RGBA8 else 3
		for p in range(0, data.size(), bpp * 2):  # un pixel sur deux suffit
			var q := ((data[p] >> 3) << 10) | ((data[p + 1] >> 3) << 5) | (data[p + 2] >> 3)
			var s: PackedInt64Array = buckets.get(q, PackedInt64Array([0, 0, 0, 0]))
			s[0] += 1
			s[1] += data[p]
			s[2] += data[p + 1]
			s[3] += data[p + 2]
			buckets[q] = s
	var keys := buckets.keys()
	keys.sort_custom(func(a: int, b: int) -> bool: return buckets[a][0] > buckets[b][0])
	var pal := PackedInt32Array()
	for q: int in keys.slice(0, 256):
		var s: PackedInt64Array = buckets[q]
		var r := roundi(float(s[1]) / s[0])
		var g := roundi(float(s[2]) / s[0])
		var b := roundi(float(s[3]) / s[0])
		pal.append((r << 16) | (g << 8) | b)
	while pal.size() < 256:
		pal.append(0)
	return pal


static func _indices(img: Image, pal: PackedInt32Array, cache: Dictionary) -> PackedByteArray:
	var data := img.get_data()
	var bpp := 4 if img.get_format() == Image.FORMAT_RGBA8 else 3
	var n := img.get_width() * img.get_height()
	var idx := PackedByteArray()
	idx.resize(n)
	for i in n:
		var p := i * bpp
		var c := (data[p] << 16) | (data[p + 1] << 8) | data[p + 2]
		var v: Variant = cache.get(c)
		if v == null:
			v = _nearest(c, pal)
			cache[c] = v
		idx[i] = v
	return idx


static func _nearest(c: int, pal: PackedInt32Array) -> int:
	var r := (c >> 16) & 0xFF
	var g := (c >> 8) & 0xFF
	var b := c & 0xFF
	var best := 0
	var best_d := 1 << 30
	for i in pal.size():
		var q := pal[i]
		var dr := r - ((q >> 16) & 0xFF)
		var dg := g - ((q >> 8) & 0xFF)
		var db := b - (q & 0xFF)
		var d := 3 * dr * dr + 4 * dg * dg + 2 * db * db
		if d < best_d:
			best_d = d
			best = i
	return best


## Plus petit rectangle qui contient tous les pixels differents.
static func _changed(a: PackedByteArray, b: PackedByteArray, w: int, h: int) -> Rect2i:
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in h:
		var row := y * w
		for x in w:
			if a[row + x] != b[row + x]:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	if x1 < 0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## LZW du GIF (taille de code minimale 8), codes emis du bit de poids faible au fort.
static func _lzw(px: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var acc := 0
	var nbits := 0
	var size := 9
	var next := 258
	var table := {}
	var codes := PackedInt32Array()
	var sizes := PackedByteArray()
	codes.append(256)
	sizes.append(size)
	var prefix := int(px[0])
	for i in range(1, px.size()):
		var k := int(px[i])
		var key := (prefix << 8) | k
		var found: Variant = table.get(key)
		if found != null:
			prefix = found
			continue
		codes.append(prefix)
		sizes.append(size)
		if next < 4096:
			table[key] = next
			next += 1
			if next > (1 << size) and size < 12:
				size += 1
		else:
			codes.append(256)
			sizes.append(size)
			table.clear()
			next = 258
			size = 9
		prefix = k
	codes.append(prefix)
	sizes.append(size)
	codes.append(257)
	sizes.append(size)
	for j in codes.size():
		acc |= codes[j] << nbits
		nbits += sizes[j]
		while nbits >= 8:
			out.append(acc & 0xFF)
			acc >>= 8
			nbits -= 8
	if nbits > 0:
		out.append(acc & 0xFF)
	return out


static func _blocks(out: PackedByteArray, data: PackedByteArray) -> void:
	for p in range(0, data.size(), 255):
		var n := mini(255, data.size() - p)
		out.append(n)
		out.append_array(data.slice(p, p + n))


static func _u16(out: PackedByteArray, v: int) -> void:
	out.append(v & 0xFF)
	out.append((v >> 8) & 0xFF)
