extends SceneTree
# Rasterise des SVG (args: scale svg1 out1 svg2 out2 ...) ; .jpg -> JPEG, sinon PNG

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var sc := float(a[0])
	var i := 1
	while i + 1 < a.size():
		var img := Image.new()
		var err := img.load_svg_from_string(FileAccess.get_file_as_string(a[i]), sc)
		print(a[i], " -> ", err, " ", img.get_size())
		if a[i + 1].ends_with(".jpg"):
			img.convert(Image.FORMAT_RGB8)
			img.save_jpg(a[i + 1], 0.92)
		else:
			img.save_png(a[i + 1])
		i += 2
	quit()
