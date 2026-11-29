class_name GifDecoder
## Lecteur de GIF animes (le moteur n'en lit pas) : les emotes animees du chat Twitch
## (Twitch, BTTV, 7TV les servent toutes en GIF). decode() est sans etat et peut tourner sur
## un thread (autoload Twitch) ; to_texture() cree la texture, sur le thread principal.

## AnimatedTexture ne garde pas plus d'images : au-dela, to_texture en saute a intervalle regulier.
const MAX_FRAMES := 256
## Garde-fou memoire : pixels decodes au plus, toutes images comprises.
const MAX_PIXELS := 1 << 24
## Delai des images a 0 ou 1 centieme : les navigateurs les jouent a 100 ms, on fait pareil.
const DEFAULT_DELAY := 0.1


## Images d'un GIF, deja composees (taille de l'ecran logique, RGBA) :
## [[Image, duree en secondes], ...]. Vide si le fichier est illisible.
static func decode(data: PackedByteArray) -> Array:
	var frames: Array = []
	if data.size() < 13 or data.slice(0, 3).get_string_from_ascii() != "GIF":
		return frames
	var width := data.decode_u16(6)
	var height := data.decode_u16(8)
	if width == 0 or height == 0 or width * height > 1 << 22:
		return frames
	var flags := data[10]
	var p := 13
	var global_table := PackedByteArray()
	if flags & 0x80:
		var size := 3 * (2 << (flags & 7))
		if p + size > data.size():
			return frames
		global_table = data.slice(p, p + size)
		p += size
	var canvas := PackedByteArray()
	canvas.resize(width * height * 4)  # transparent
	var delay := DEFAULT_DELAY
	var disposal := 0
	var transparent := -1
	while p < data.size() and (frames.size() + 1) * width * height <= MAX_PIXELS:
		var block := data[p]
		p += 1
		if block == 0x3B:  # fin
			break
		if block == 0x21:  # extension
			if p >= data.size():
				break
			var label := data[p]
			p += 1
			if label == 0xF9 and p + 5 <= data.size():  # Graphic Control : delai, transparence
				var packed := data[p + 1]
				disposal = (packed >> 2) & 7
				var cs := data.decode_u16(p + 2)
				delay = cs / 100.0 if cs >= 2 else DEFAULT_DELAY
				transparent = data[p + 4] if packed & 1 else -1
			p = _skip_blocks(data, p)
			continue
		if block != 0x2C or p + 9 > data.size():  # descripteur d'image, sinon fichier abime
			break
		var left := data.decode_u16(p)
		var top := data.decode_u16(p + 2)
		var w := data.decode_u16(p + 4)
		var h := data.decode_u16(p + 6)
		var image_flags := data[p + 8]
		p += 9
		var table := global_table
		if image_flags & 0x80:
			var size := 3 * (2 << (image_flags & 7))
			if p + size > data.size():
				break
			table = data.slice(p, p + size)
			p += size
		if p >= data.size():
			break
		var min_code_size := data[p]
		p += 1
		var lzw := PackedByteArray()
		while p < data.size() and data[p] != 0:
			var n := data[p]
			lzw.append_array(data.slice(p + 1, p + 1 + n))
			p += 1 + n
		p += 1
		if min_code_size < 1 or min_code_size > 11:
			break
		var indices := _lzw(lzw, min_code_size, w * h)
		var previous := canvas.duplicate() if disposal == 3 else PackedByteArray()
		var rows := _row_order(h, bool(image_flags & 0x40))
		for row in h:
			var y := top + rows[row]
			if y >= height:
				continue
			for col in w:
				var x := left + col
				var index := indices[row * w + col]
				if x >= width or index == transparent or index * 3 + 2 >= table.size():
					continue
				var o := (y * width + x) * 4
				canvas[o] = table[index * 3]
				canvas[o + 1] = table[index * 3 + 1]
				canvas[o + 2] = table[index * 3 + 2]
				canvas[o + 3] = 255
		frames.append([Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, canvas), delay])
		# Ce qui reste a l'ecran pour l'image suivante.
		if disposal == 2:
			for y in range(top, mini(top + h, height)):
				for x in range(left, mini(left + w, width)):
					canvas.encode_u32((y * width + x) * 4, 0)
		elif disposal == 3:
			canvas = previous
		delay = DEFAULT_DELAY
		disposal = 0
		transparent = -1
	return frames


## Une image fixe, ou une AnimatedTexture qui se joue toute seule partout (RichTextLabel compris).
static func to_texture(frames: Array) -> Texture2D:
	if frames.is_empty():
		return null
	if frames.size() == 1:
		return ImageTexture.create_from_image(frames[0][0])
	# Trop d'images : une sur `step`, qui dure le temps de celles sautees (meme vitesse, meme boucle).
	var step := ceili(frames.size() / float(MAX_FRAMES))
	var count := ceili(frames.size() / float(step))
	var texture := AnimatedTexture.new()
	texture.frames = count
	for i in count:
		var duration := 0.0
		for j in range(i * step, mini((i + 1) * step, frames.size())):
			duration += float(frames[j][1])
		texture.set_frame_texture(i, ImageTexture.create_from_image(frames[i * step][0]))
		texture.set_frame_duration(i, duration)
	return texture


## Saute des sous-blocs (taille, octets...) jusqu'au bloc vide.
static func _skip_blocks(data: PackedByteArray, p: int) -> int:
	while p < data.size() and data[p] != 0:
		p += 1 + data[p]
	return p + 1


## Ordre des lignes : entrelace (passes 8, 8, 4, 2) ou de haut en bas.
static func _row_order(h: int, interlaced: bool) -> PackedInt32Array:
	var rows := PackedInt32Array()
	if not interlaced:
		rows.resize(h)
		for i in h:
			rows[i] = i
		return rows
	for pass_: Vector2i in [Vector2i(0, 8), Vector2i(4, 8), Vector2i(2, 4), Vector2i(1, 2)]:
		for y in range(pass_.x, h, pass_.y):
			rows.append(y)
	return rows


## Decompression LZW des index de couleur (codes de taille variable, bits de poids faible d'abord).
static func _lzw(data: PackedByteArray, min_code_size: int, count: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(count)
	data.append_array(PackedByteArray([0, 0, 0]))  # lecture de 3 octets sans deborder
	var clear := 1 << min_code_size
	var end := clear + 1
	var prefix := PackedInt32Array()
	prefix.resize(4096)
	var suffix := PackedByteArray()
	suffix.resize(4096)
	var first := PackedByteArray()
	first.resize(4096)
	for i in clear:
		prefix[i] = -1
		suffix[i] = i
		first[i] = i
	var stack := PackedByteArray()
	stack.resize(4097)
	var size := min_code_size + 1
	var next := clear + 2
	var prev := -1
	var bit := 0
	var bits := (data.size() - 3) * 8
	var o := 0
	while bit + size <= bits and o < count:
		var at := bit >> 3
		var code := ((data[at] | data[at + 1] << 8 | data[at + 2] << 16) >> (bit & 7)) & ((1 << size) - 1)
		bit += size
		if code == clear:
			size = min_code_size + 1
			next = clear + 2
			prev = -1
			continue
		if code == end:
			break
		if prev == -1:
			if code >= clear:
				break
			out[o] = code
			o += 1
			prev = code
			continue
		if code > next:
			break
		var sp := 0
		var c := code
		if code == next:  # le code qu'on est en train de definir : prev + premier de prev
			stack[0] = first[prev]
			sp = 1
			c = prev
		while c >= 0:
			stack[sp] = suffix[c]
			sp += 1
			c = prefix[c]
		var head := stack[sp - 1]
		while sp > 0 and o < count:
			sp -= 1
			out[o] = stack[sp]
			o += 1
		if next < 4096:
			prefix[next] = prev
			suffix[next] = head
			first[next] = first[prev]
			next += 1
			if next == 1 << size and size < 12:
				size += 1
		prev = code
	return out
